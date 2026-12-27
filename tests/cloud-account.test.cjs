require('../tools/test-runtime.cjs');
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const Module = require('module');

const calls = [];
let mockHandler = null;

const mockDeviceInfo = {
  marketName: 'HUAWEI Mate 80 Pro',
  productModel: 'ALN-AL00',
  osFullName: 'HarmonyOS 6.0'
};

const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.ArkTS') {
    return {
      util: {
        TextDecoder: {
          create: () => ({
            decodeToString: (bytes) => Buffer.from(bytes).toString('utf8')
          })
        },
        Base64Helper: class {
          encodeToStringSync(bytes) {
            return Buffer.from(bytes).toString('base64');
          }
        }
      }
    };
  }
  if (name === '@kit.BasicServicesKit') {
    return {
      deviceInfo: mockDeviceInfo
    };
  }
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST', PUT: 'PUT', PATCH: 'PATCH', DELETE: 'DELETE' },
        HttpDataType: { STRING: 'STRING', ARRAY_BUFFER: 'ARRAY_BUFFER' },
        createHttp: () => ({
          request: async (url, options) => {
            calls.push({ url, options });
            if (typeof mockHandler === 'function') {
              return mockHandler(url, options);
            }
            return { responseCode: 200, result: '{}', header: {} };
          },
          destroy: () => {}
        })
      }
    };
  }
  return original.call(this, name, ...args);
};

const { AppSettings } = require('../entry/src/main/ets/model/AppSettings.ets');
const { parseSseBuffer } = require('../entry/src/main/ets/service/CloudSyncService.ets');
const {
  CloudAccountService,
  CloudNotificationInboxState,
  CloudNotificationItem,
  CloudPendingRegistration,
  collectUnseenNotifications,
  DEFAULT_CLOUD_SERVER_URL,
  detectAvatarMimeType,
  detectCloudDeviceIdentity,
  isCloudAvatarPath,
  isSingleDevicePrivateNotification,
  MAX_AVATAR_BYTES,
  MAX_SHOWN_NOTIFICATION_IDS,
  shouldAcceptCloudNotification
} = require('../entry/src/main/ets/service/CloudAccountService.ets');

(async () => {
  assert.strictEqual(DEFAULT_CLOUD_SERVER_URL, 'https://sync.pigeon-lin.top');
  assert.strictEqual(MAX_AVATAR_BYTES, 256 * 1024);
  assert.strictEqual(MAX_SHOWN_NOTIFICATION_IDS, 256);

  const defaultIdentity = detectCloudDeviceIdentity('harmony-dev-1');
  assert.strictEqual(defaultIdentity.appVersion, '1.9.0');
  assert.strictEqual(defaultIdentity.platform, 'harmonyos');

  const identity = detectCloudDeviceIdentity('harmony-dev-1', '', '1.7.1');
  assert.strictEqual(identity.deviceId, 'harmony-dev-1');
  assert.strictEqual(identity.deviceName, 'HUAWEI Mate 80 Pro');
  assert.strictEqual(identity.platform, 'harmonyos');
  assert.strictEqual(identity.osInfo, 'HarmonyOS 6.0');
  assert.strictEqual(identity.appVersion, '1.7.1');

  const filteredUnknown = detectCloudDeviceIdentity('harmony-dev-1', '未知设备', '1.7.1');
  assert.strictEqual(filteredUnknown.deviceName, 'HUAWEI Mate 80 Pro');

  mockDeviceInfo.marketName = '';
  mockDeviceInfo.productModel = '';
  const fallbackUnknown = detectCloudDeviceIdentity('harmony-dev-1', '未知设备', '1.7.1');
  assert.strictEqual(fallbackUnknown.deviceName, 'HarmonyOS 设备');
  mockDeviceInfo.marketName = 'HUAWEI Mate 80 Pro';
  mockDeviceInfo.productModel = 'ALN-AL00';

  const token = 't'.repeat(48);

  // 1. /v1/auth/info
  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({
      ok: true,
      passwordAuth: true,
      registrationMode: 'approval',
      supportsRegistrationTicket: true,
      supportsPairCode: true,
      legacyTokensEnabled: false,
      hasUsers: true
    }),
    header: {}
  });
  const info = await CloudAccountService.getAuthInfo(DEFAULT_CLOUD_SERVER_URL);
  assert.strictEqual(calls[calls.length - 1].url, 'https://sync.pigeon-lin.top/v1/auth/info');
  assert.strictEqual(info.passwordAuth, true);
  assert.strictEqual(info.registrationMode, 'approval');
  assert.strictEqual(info.supportsRegistrationTicket, true);
  assert.strictEqual(info.supportsPairCode, true);
  assert.strictEqual(info.hasUsers, true);

  // 2. /v1/auth/register (201 active & 202 pending)
  mockHandler = () => ({
    responseCode: 201,
    result: JSON.stringify({
      status: 'active',
      userId: 'lin',
      role: 'admin',
      token,
      deviceId: 'harmony-dev-1',
      deviceName: 'HUAWEI Mate 80 Pro'
    }),
    header: {}
  });
  const regActive = await CloudAccountService.register(
    DEFAULT_CLOUD_SERVER_URL, 'lin', 'secret123', 'Lin', 'first admin', identity);
  assert.strictEqual(regActive.status, 'active');
  assert.strictEqual(regActive.userId, 'lin');
  assert.strictEqual(regActive.role, 'admin');
  assert.strictEqual(regActive.token, token);
  const regCall = calls[calls.length - 1];
  assert.strictEqual(regCall.options.header['X-Device-Id'], 'harmony-dev-1');
  assert.strictEqual(regCall.options.header['X-Device-Name'], 'HUAWEI Mate 80 Pro');
  assert.strictEqual(regCall.options.header['X-Device-Platform'], 'harmonyos');
  assert.strictEqual(regCall.options.header['X-Device-Os'], 'HarmonyOS 6.0');
  assert.strictEqual(regCall.options.header['X-App-Version'], '1.7.1');

  mockHandler = () => ({
    responseCode: 202,
    result: JSON.stringify({
      status: 'pending',
      registrationTicket: 'ticket-abc-123',
      deviceId: 'harmony-dev-1',
      message: '等待管理员审批'
    }),
    header: {}
  });
  const regPending = await CloudAccountService.register(
    DEFAULT_CLOUD_SERVER_URL, 'alice', 'secret123', 'Alice', '手机接入', identity);
  assert.strictEqual(regPending.status, 'pending');
  assert.strictEqual(regPending.registrationTicket, 'ticket-abc-123');

  // 3. /v1/auth/register/claim (202 pending -> 200 active / 403 rejected / 410 expired)
  mockHandler = () => ({ responseCode: 202, result: JSON.stringify({ status: 'pending', message: '仍在审批' }), header: {} });
  const claimPending = await CloudAccountService.claimRegistration(DEFAULT_CLOUD_SERVER_URL, 'ticket-abc-123', identity);
  assert.strictEqual(claimPending.status, 'pending');

  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({ status: 'active', userId: 'alice', role: 'member', token, deviceId: 'harmony-dev-1' }),
    header: {}
  });
  const claimActive = await CloudAccountService.claimRegistration(DEFAULT_CLOUD_SERVER_URL, 'ticket-abc-123', identity);
  assert.strictEqual(claimActive.status, 'active');
  assert.strictEqual(claimActive.token, token);

  mockHandler = () => ({ responseCode: 403, result: JSON.stringify({ error: '管理员已拒绝' }), header: {} });
  const claimRejected = await CloudAccountService.claimRegistration(DEFAULT_CLOUD_SERVER_URL, 'ticket-abc-123', identity);
  assert.strictEqual(claimRejected.status, 'rejected');
  assert.strictEqual(claimRejected.message, '管理员已拒绝');

  mockHandler = () => ({ responseCode: 410, result: JSON.stringify({ error: 'ticket expired' }), header: {} });
  const claimExpired = await CloudAccountService.claimRegistration(DEFAULT_CLOUD_SERVER_URL, 'ticket-abc-123', identity);
  assert.strictEqual(claimExpired.status, 'expired');

  // 4. /v1/auth/login & /v1/auth/pair-code & /v1/auth/pair-exchange & /v1/auth/me & /v1/auth/password & /v1/auth/logout
  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({
      userId: 'lin',
      role: 'admin',
      displayName: '鸽子林',
      subtitle: '计算机学院',
      hasAvatar: true,
      avatarUpdatedAt: 1797138000000,
      token,
      deviceId: 'harmony-dev-1',
      deviceName: 'Mate 80 Pro',
      authType: 'password'
    }),
    header: {}
  });
  const loginRes = await CloudAccountService.login(DEFAULT_CLOUD_SERVER_URL, 'lin', 'secret123', identity);
  assert.strictEqual(loginRes.displayName, '鸽子林');
  assert.strictEqual(loginRes.hasAvatar, true);
  assert.strictEqual(loginRes.token, token);

  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({ pairCode: '948201', expiresAt: 1797138300000, expiresInSeconds: 300 }),
    header: {}
  });
  const pairCreated = await CloudAccountService.createPairCode(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1');
  assert.strictEqual(pairCreated.pairCode, '948201');
  assert.strictEqual(pairCreated.expiresInSeconds, 300);

  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({
      user: { id: 'lin', role: 'admin', displayName: '鸽子林', subtitle: '签名', hasAvatar: false },
      token,
      device: { deviceId: 'harmony-dev-2', deviceName: 'HarmonyOS Tablet' },
      authType: 'pair_code'
    }),
    header: {}
  });
  const pairExchanged = await CloudAccountService.exchangePairCode(DEFAULT_CLOUD_SERVER_URL, '948201', identity);
  assert.strictEqual(pairExchanged.userId, 'lin');
  assert.strictEqual(pairExchanged.deviceId, 'harmony-dev-2');
  assert.strictEqual(pairExchanged.authType, 'pair_code');

  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({
      userId: 'lin',
      role: 'admin',
      displayName: '鸽子林',
      subtitle: '签名',
      hasAvatar: true,
      avatarUpdatedAt: 1797138100000,
      authType: 'password',
      hasPassword: true,
      device: { deviceId: 'harmony-dev-1', deviceName: 'Mate 80 Pro', isCurrent: true, sseOnline: true }
    }),
    header: {}
  });
  const me = await CloudAccountService.getMe(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', identity);
  assert.strictEqual(me.hasPassword, true);
  assert.strictEqual(me.device.isCurrent, true);
  assert.strictEqual(me.device.sseOnline, true);
  const meCall = calls[calls.length - 1];
  assert.strictEqual(meCall.options.header['X-Device-Id'], 'harmony-dev-1');
  assert.strictEqual(meCall.options.header['X-Device-Name'], 'HUAWEI Mate 80 Pro');
  assert.strictEqual(meCall.options.header['X-Device-Platform'], 'harmonyos');
  assert.strictEqual(meCall.options.header['X-Device-Os'], 'HarmonyOS 6.0');
  assert.strictEqual(meCall.options.header['X-App-Version'], '1.7.1');

  await CloudAccountService.getMe(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1');
  const meDefaultCall = calls[calls.length - 1];
  assert.strictEqual(meDefaultCall.options.header['X-Device-Platform'], 'harmonyos');
  assert.strictEqual(meDefaultCall.options.header['X-Device-Name'], 'HUAWEI Mate 80 Pro');

  mockHandler = () => ({ responseCode: 200, result: '{"ok":true}', header: {} });
  await CloudAccountService.changePassword(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', 'old123', 'new12345', true);
  const pwdBody = JSON.parse(calls[calls.length - 1].options.extraData);
  assert.strictEqual(pwdBody.currentPassword, 'old123');
  assert.strictEqual(pwdBody.newPassword, 'new12345');
  assert.strictEqual(pwdBody.revokeOtherSessions, true);
  await CloudAccountService.logout(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1');
  assert.strictEqual(calls[calls.length - 1].url, 'https://sync.pigeon-lin.top/v1/auth/logout');

  // 5. /v1/auth/profile GET & PATCH
  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({ displayName: 'Lin', subtitle: 'HarmonyOS', hasAvatar: true, avatarUpdatedAt: 1797138200000 }),
    header: {}
  });
  const prof = await CloudAccountService.getProfile(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1');
  assert.strictEqual(prof.displayName, 'Lin');
  const profPatched = await CloudAccountService.updateProfile(
    DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', 'Lin Updated', 'New Sub');
  assert.strictEqual(calls[calls.length - 1].options.method, 'PATCH');
  assert.strictEqual(profPatched.hasAvatar, true);

  // 6. /v1/auth/profile/avatar (GET 200 / 304 / 404 + PUT validation + DELETE)
  const pngBytes = new Uint8Array([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01]);
  const jpgBytes = new Uint8Array([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
  const webpBytes = new Uint8Array([0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50]);
  assert.strictEqual(detectAvatarMimeType(pngBytes), 'image/png');
  assert.strictEqual(detectAvatarMimeType(jpgBytes), 'image/jpeg');
  assert.strictEqual(detectAvatarMimeType(webpBytes), 'image/webp');
  assert.throws(() => detectAvatarMimeType(new Uint8Array([0x47, 0x49, 0x46, 0x38])), /PNG/);
  assert.throws(() => detectAvatarMimeType(new Uint8Array(MAX_AVATAR_BYTES + 1)), /256 KB/);
  assert.strictEqual(isCloudAvatarPath('/data/files/cloud_avatar_123.png', '/data/files'), true);
  assert.strictEqual(isCloudAvatarPath('/data/files/../cloud_avatar_123.png', '/data/files'), false);

  mockHandler = () => ({
    responseCode: 200,
    result: pngBytes.buffer,
    header: { ETag: '"avatar-v1"', 'Content-Type': 'image/png' }
  });
  const avOk = await CloudAccountService.downloadAvatar(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', '');
  assert.strictEqual(avOk.status, 'ok');
  assert.strictEqual(avOk.etag, '"avatar-v1"');
  assert.strictEqual(avOk.mimeType, 'image/png');
  assert.strictEqual(avOk.bytes.length, pngBytes.length);

  mockHandler = () => ({ responseCode: 304, result: new ArrayBuffer(0), header: { etag: '"avatar-v1"' } });
  const av304 = await CloudAccountService.downloadAvatar(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', '"avatar-v1"');
  assert.strictEqual(av304.status, 'not_modified');
  assert.strictEqual(calls[calls.length - 1].options.header['If-None-Match'], '"avatar-v1"');

  mockHandler = () => ({ responseCode: 404, result: new ArrayBuffer(0), header: {} });
  const av404 = await CloudAccountService.downloadAvatar(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', '');
  assert.strictEqual(av404.status, 'missing');

  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({ displayName: 'Lin', subtitle: '', hasAvatar: true, avatarUpdatedAt: 1797138300000 }),
    header: {}
  });
  const avUp = await CloudAccountService.uploadAvatar(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', webpBytes);
  assert.strictEqual(calls[calls.length - 1].options.method, 'PUT');
  assert.strictEqual(
    JSON.parse(calls[calls.length - 1].options.extraData).dataBase64,
    Buffer.from(webpBytes).toString('base64')
  );
  assert.strictEqual(avUp.hasAvatar, true);

  await assert.rejects(
    CloudAccountService.uploadAvatar(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', new Uint8Array([1, 2, 3, 4])),
    /PNG/
  );
  await CloudAccountService.deleteAvatar(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1');
  assert.strictEqual(calls[calls.length - 1].options.method, 'DELETE');

  // 7. /v1/auth/devices GET/PATCH/DELETE
  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({
      devices: [
        { deviceId: 'harmony-dev-1', deviceName: 'Mate 80 Pro', platform: 'harmonyos', isCurrent: true, sseOnline: true, hasPushRegistration: true },
        { deviceId: 'win-pc', deviceName: 'Windows Desktop', platform: 'windows', isCurrent: false, sseOnline: false, hasPushRegistration: false }
      ]
    }),
    header: {}
  });
  const devs = await CloudAccountService.listDevices(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1');
  assert.strictEqual(devs.length, 2);
  assert.strictEqual(devs[0].hasPushRegistration, true);

  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({ device: { deviceId: 'harmony-dev-1', deviceName: '我的 Mate 80' } }),
    header: {}
  });
  const renamedCur = await CloudAccountService.renameDevice(
    DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', 'harmony-dev-1', '我的 Mate 80', 'HarmonyOS 6', '1.7');
  assert.strictEqual(calls[calls.length - 1].url, 'https://sync.pigeon-lin.top/v1/auth/devices/current');
  assert.strictEqual(calls[calls.length - 1].options.method, 'PATCH');
  assert.strictEqual(renamedCur.deviceName, '我的 Mate 80');

  await CloudAccountService.renameDevice(
    DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', 'win-pc', '办公室电脑');
  assert.strictEqual(calls[calls.length - 1].url, 'https://sync.pigeon-lin.top/v1/auth/devices/win-pc');

  await CloudAccountService.revokeDevice(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', 'win-pc');
  assert.strictEqual(calls[calls.length - 1].options.method, 'DELETE');
  assert.strictEqual(calls[calls.length - 1].url, 'https://sync.pigeon-lin.top/v1/auth/devices/win-pc');

  // 8. /v1/notifications?since= + collectUnseenNotifications deduplication & 256 cap
  mockHandler = () => ({
    responseCode: 200,
    result: JSON.stringify({
      latestSeq: 12,
      serverTimeMs: 1797138400000,
      items: [
        { seq: 11, id: 'n-11', kind: 'homework', title: '新作业', body: '高数第 3 章', createdAt: 1797138390000 },
        { seq: 12, id: 'n-12', kind: 'system', title: '同步完成', body: '设备接入', createdAt: 1797138395000 }
      ]
    }),
    header: {}
  });
  const notifResp = await CloudAccountService.fetchNotifications(DEFAULT_CLOUD_SERVER_URL, token, 'harmony-dev-1', 10, 50);
  assert.strictEqual(calls[calls.length - 1].url, 'https://sync.pigeon-lin.top/v1/notifications?since=10&limit=50&deviceId=harmony-dev-1');
  assert.strictEqual(notifResp.latestSeq, 12);
  assert.strictEqual(notifResp.items.length, 2);

  const inbox = new CloudNotificationInboxState();
  const batch1 = collectUnseenNotifications(inbox, notifResp.items, notifResp.latestSeq);
  assert.strictEqual(batch1.length, 2);
  assert.strictEqual(inbox.lastSeq, 12);
  assert.deepStrictEqual(inbox.shownIds, ['n-11', 'n-12']);

  // Duplicate pull should yield 0 unseen
  const batchDup = collectUnseenNotifications(inbox, notifResp.items, 12);
  assert.strictEqual(batchDup.length, 0);

  // Overflow beyond 256 shownIds trims oldest entries
  const many = [];
  for (let i = 1; i <= 260; i++) {
    const item = new CloudNotificationItem();
    item.seq = 100 + i;
    item.id = `bulk-${i}`;
    item.title = `T${i}`;
    item.body = `B${i}`;
    many.push(item);
  }
  const batchMany = collectUnseenNotifications(inbox, many, 360);
  assert.strictEqual(batchMany.length, 260);
  assert.strictEqual(inbox.lastSeq, 360);
  assert.strictEqual(inbox.shownIds.length, 256);
  assert.strictEqual(inbox.shownIds[0], 'bulk-5');
  assert.strictEqual(inbox.shownIds[255], 'bulk-260');

  // 8.5 Single-device private notification isolation (test-push & session_expired)
  assert.strictEqual(isSingleDevicePrivateNotification('test-push:123', 'system'), true);
  assert.strictEqual(isSingleDevicePrivateNotification('any-id', 'test'), true);
  assert.strictEqual(isSingleDevicePrivateNotification('any-id', 'session_expired'), true);
  assert.strictEqual(isSingleDevicePrivateNotification('sessionExpired-1', 'system'), true);
  assert.strictEqual(isSingleDevicePrivateNotification('hw-101', 'homework'), false);

  const foreignTestPush = new CloudNotificationItem();
  foreignTestPush.seq = 400;
  foreignTestPush.id = 'test-push:123';
  foreignTestPush.kind = 'test';
  foreignTestPush.sourceDeviceId = 'win-pc-1';
  assert.strictEqual(shouldAcceptCloudNotification(foreignTestPush, 'harmony-dev-1'), false);

  const foreignSessionExpired = new CloudNotificationItem();
  foreignSessionExpired.seq = 401;
  foreignSessionExpired.id = 'sessionExpired-1';
  foreignSessionExpired.kind = 'session_expired';
  foreignSessionExpired.sourceDeviceId = 'android-2';
  assert.strictEqual(shouldAcceptCloudNotification(foreignSessionExpired, 'harmony-dev-1'), false);

  const ownTestPush = new CloudNotificationItem();
  ownTestPush.seq = 402;
  ownTestPush.id = 'test-push:456';
  ownTestPush.kind = 'test';
  ownTestPush.sourceDeviceId = 'harmony-dev-1';
  assert.strictEqual(shouldAcceptCloudNotification(ownTestPush, 'harmony-dev-1'), true);

  const sharedHomework = new CloudNotificationItem();
  sharedHomework.seq = 403;
  sharedHomework.id = 'hw-shared-1';
  sharedHomework.kind = 'homework';
  sharedHomework.sourceDeviceId = 'win-pc-1';
  assert.strictEqual(shouldAcceptCloudNotification(sharedHomework, 'harmony-dev-1'), true);

  const isolatedInbox = new CloudNotificationInboxState();
  const isolatedAccepted = collectUnseenNotifications(
    isolatedInbox,
    [foreignTestPush, foreignSessionExpired, ownTestPush, sharedHomework],
    403,
    'harmony-dev-1'
  );
  assert.strictEqual(isolatedAccepted.length, 2);
  assert.deepStrictEqual(isolatedAccepted.map((x) => x.id), ['test-push:456', 'hw-shared-1']);
  assert.strictEqual(isolatedInbox.lastSeq, 403);
  assert.deepStrictEqual(isolatedInbox.shownIds, ['test-push:456', 'hw-shared-1']);

  // 9. parseSseBuffer for profile_update, profile_updated, notification, push_token_invalid
  const sseEvents = [];
  const sseRaw = [
    'event: profile_update\ndata: {"updatedBy":"win-pc","displayName":"新昵称","subtitle":"新签名","hasAvatar":true,"avatarUpdatedAt":1797138500000,"serverTimeMs":1797138500001}\n\n',
    'event: profile_updated\ndata: {"updatedBy":"android-1","displayName":"兼容昵称","subtitle":"","hasAvatar":false,"avatarUpdatedAt":0,"serverTimeMs":1797138500002}\n\n',
    'event: notification\ndata: {"sourceDeviceId":"server","items":[{"seq":401,"id":"sse-n1","kind":"due_soon","title":"作业即将截止","body":"编译原理实验","createdAt":1797138500003}],"serverTimeMs":1797138500004}\n\n',
    'event: push_token_invalid\ndata: {"deviceId":"harmony-dev-1","reason":"80300007","serverTimeMs":1797138500005}\n\n'
  ].join('');
  const sseRest = parseSseBuffer(sseRaw, (name, p) => sseEvents.push({ name, p }));
  assert.strictEqual(sseRest, '');
  assert.strictEqual(sseEvents.length, 4);
  assert.strictEqual(sseEvents[0].name, 'profile_update');
  assert.strictEqual(sseEvents[0].p.displayName, '新昵称');
  assert.strictEqual(sseEvents[0].p.subtitle, '新签名');
  assert.strictEqual(sseEvents[0].p.hasAvatar, true);
  assert.strictEqual(sseEvents[0].p.avatarUpdatedAt, 1797138500000);
  assert.strictEqual(sseEvents[1].name, 'profile_updated');
  assert.strictEqual(sseEvents[1].p.displayName, '兼容昵称');
  assert.strictEqual(sseEvents[1].p.hasAvatar, false);
  assert.strictEqual(sseEvents[2].name, 'notification');
  assert.strictEqual(sseEvents[2].p.notifications.length, 1);
  assert.strictEqual(sseEvents[2].p.notifications[0].seq, 401);
  assert.strictEqual(sseEvents[2].p.notifications[0].id, 'sse-n1');
  assert.strictEqual(sseEvents[2].p.notifications[0].title, '作业即将截止');
  assert.strictEqual(sseEvents[2].p.notifications[0].sourceDeviceId, 'server');
  assert.strictEqual(sseEvents[3].name, 'push_token_invalid');
  assert.strictEqual(sseEvents[3].p.deviceId, 'harmony-dev-1');
  assert.strictEqual(sseEvents[3].p.reason, '80300007');

  // 10. AppSettings & CloudPendingRegistration & Obfuscation whitelist check
  const pendingCopy = CloudPendingRegistration.from({
    serverUrl: ' https://sync.pigeon-lin.top ',
    username: ' alice ',
    deviceId: 'harmony-dev-1',
    deviceName: 'Mate 80 Pro',
    registrationTicket: ' ticket-1 ',
    createdAtMs: 12345
  });
  assert.strictEqual(pendingCopy.serverUrl, 'https://sync.pigeon-lin.top');
  assert.strictEqual(pendingCopy.username, 'alice');
  assert.strictEqual(pendingCopy.registrationTicket, 'ticket-1');

  const settings = AppSettings.from({
    cloudAccountUserId: 'lin',
    cloudAccountRole: 'admin',
    cloudAccountAuthType: 'password',
    cloudAccountDeviceName: 'Mate 80 Pro',
    cloudAvatarPath: '/data/files/cloud_avatar_1.png',
    cloudAvatarEtag: '"etag-1"',
    cloudAvatarUpdatedAt: 1797138500000,
    cloudPushCategory: 'huawei_direct',
    cloudPushProfile: 'release'
  });
  assert.strictEqual(settings.cloudSyncUrl, '');
  assert.strictEqual(settings.cloudPushUrl, '');
  assert.strictEqual(settings.cloudAccountUserId, 'lin');
  assert.strictEqual(settings.cloudPushCategory, 'huawei_direct');
  assert.strictEqual(settings.cloudPushProfile, 'release');

  const obfRules = fs.readFileSync(path.resolve(__dirname, '../entry/obfuscation-rules.txt'), 'utf8');
  for (const prop of [
    'cloudAccountUserId', 'cloudAvatarPath', 'cloudAvatarEtag', 'cloudPushCategory', 'cloudPushProfile',
    'pushEnabled', 'pushCategory', 'pushProfile', 'enableSseNotifications',
    'registrationTicket', 'pairCode', 'dataBase64', 'latestSeq', 'shownIds', 'lastSeq',
    'channels', 'cloudPushExternalChannelType', 'cloudPushExternalChannelUrl', 'cloudPushExternalChannelToken'
  ]) {
    assert.ok(new RegExp(`^${prop}$`, 'm').test(obfRules), `obfuscation-rules.txt missing ${prop}`);
  }

  console.log('统一云账号、头像缓存、设备治理、离线通知收件箱与 SSE 协议测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
