require('../tools/test-runtime.cjs');
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const Module = require('module');

const calls = [];
let responseCode = 200;
let responseBody = '{"ok":true,"protocol":1,"userId":"lin","serverRev":3,"serverTimeMs":1797138000000}';
const original = Module._load;
Module._load = function(name, ...args) {
  if (name === '@kit.ArkTS') {
    return {
      util: {
        TextDecoder: {
          create: () => ({
            decodeToString: (bytes) => Buffer.from(bytes).toString('utf8')
          })
        }
      }
    };
  }
  if (name === '@kit.NetworkKit') {
    return {
      http: {
        RequestMethod: { GET: 'GET', POST: 'POST', PUT: 'PUT', DELETE: 'DELETE' },
        HttpDataType: { STRING: 'STRING' },
        createHttp: () => ({
          request: async (url, options) => {
            calls.push({ url, options });
            return { responseCode, result: responseCode >= 200 && responseCode < 300 ? responseBody : '{"error":"unauthorized"}' };
          },
          destroy: () => {}
        })
      }
    };
  }
  return original.call(this, name, ...args);
};

const { LocalState } = require('../entry/src/main/ets/model/AppSettings.ets');
const { TodoItem, TodoKind, TodoPriority } = require('../entry/src/main/ets/model/TodoItem.ets');
const {
  applySyncResponse,
  buildCloudSyncPairingUri,
  buildSyncRequest,
  CloudSyncLocalState,
  CloudSyncService,
  normalizeCloudSyncUrl,
  parseCloudSyncPairingUri,
  parseSseBuffer,
  recordLocalFlag,
  recordManualDelete,
  recordManualUpsert,
  seedInitialPending
} = require('../entry/src/main/ets/service/CloudSyncService.ets');

(async () => {
  // 1. URL normalization and pairing URI round-trip
  assert.strictEqual(normalizeCloudSyncUrl(' https://sync.example.com/ '), 'https://sync.example.com');
  assert.strictEqual(normalizeCloudSyncUrl('https://sync.example.com:8443/'), 'https://sync.example.com:8443');
  assert.strictEqual(normalizeCloudSyncUrl('http://127.0.0.1:8080/'), 'http://127.0.0.1:8080');
  assert.throws(() => normalizeCloudSyncUrl('http://sync.pigeon-lin.top'), /https/);
  assert.throws(() => normalizeCloudSyncUrl('https://'), /https|无效/);
  assert.throws(() => normalizeCloudSyncUrl('https://user@sync.example.com'), /https|无效/);
  assert.throws(() => normalizeCloudSyncUrl('ftp://sync.example.com'), /https|无效/);
  const token = 't'.repeat(48);
  const pairUri = buildCloudSyncPairingUri('https://sync.example.com/', token);
  const parsed = parseCloudSyncPairingUri(pairUri);
  assert.ok(parsed);
  assert.strictEqual(parsed.url, 'https://sync.example.com');
  assert.strictEqual(parsed.token, token);
  assert.strictEqual(parseCloudSyncPairingUri('invalid://uri'), null);

  // 2. Health check HTTP request
  const health = await CloudSyncService.checkHealth('https://sync.example.com', token);
  assert.strictEqual(health.ok, true);
  assert.strictEqual(health.userId, 'lin');
  assert.strictEqual(health.serverRev, 3);
  assert.strictEqual(calls[0].url, 'https://sync.example.com/v1/health');
  assert.strictEqual(calls[0].options.header.Authorization, `Bearer ${token}`);

  // 3. Initial seed + push + remote merge (Windows -> HarmonyOS) + delete tombstone + flag toggle off
  const state = new CloudSyncLocalState();
  const existing = new TodoItem();
  existing.id = 'man-hm-1';
  existing.kind = TodoKind.Custom;
  existing.title = '鸿蒙本地自建';
  existing.priority = TodoPriority.Normal;

  const toDelete = new TodoItem();
  toDelete.id = 'man-del-1';
  toDelete.kind = TodoKind.Custom;
  toDelete.title = '等待远端删除';

  const manualTodos = [existing, toDelete];
  const localState = new LocalState();
  localState.done = ['hw-cx-work-888'];
  localState.starred = ['man-hm-1'];

  seedInitialPending(state, manualTodos, localState, 1797138000000);
  const [req, sentTs] = buildSyncRequest(state);
  assert.strictEqual(req.protocol, 1);
  assert.strictEqual(req.cursorRev, 0);
  assert.ok(req.changes.length >= 4);

  responseBody = JSON.stringify({
    protocol: 1,
    serverRev: 15,
    serverTimeMs: 1797138005000,
    acks: req.changes.map((c, idx) => ({ kind: c.kind, id: c.id, rev: idx + 1, accepted: true })),
    changes: [
      {
        kind: 'manual_todo',
        id: 'man-win-99',
        rev: 13,
        updatedAtMs: 1797138001000,
        updatedBy: 'win-pc',
        deleted: false,
        payload: { title: '电脑新建待办', dueAtMs: 1797200000000, remindAtMs: null, priority: 'high', tags: ['跨端'], note: '来自 Windows' }
      },
      {
        kind: 'manual_todo',
        id: 'man-del-1',
        rev: 14,
        updatedAtMs: 1797138002000,
        updatedBy: 'android-1',
        deleted: true,
        payload: null
      },
      {
        kind: 'local_flag',
        id: 'done:hw-cx-work-888',
        rev: 15,
        updatedAtMs: 1797138003000,
        updatedBy: 'win-pc',
        deleted: false,
        payload: { enabled: false }
      }
    ]
  });

  const resp = await CloudSyncService.sync('https://sync.example.com', token, 'harmony-dev-1', req);
  assert.strictEqual(calls[1].url, 'https://sync.example.com/v1/sync');
  assert.strictEqual(calls[1].options.header['X-Device-Id'], 'harmony-dev-1');

  const outcome = applySyncResponse(state, sentTs, resp, manualTodos, localState, 1797138005000);
  assert.strictEqual(outcome.succeeded, true);
  assert.strictEqual(outcome.manualTodosChanged, true);
  assert.strictEqual(outcome.localStateChanged, true);
  assert.strictEqual(state.cursorRev, 15);
  assert.strictEqual(Object.keys(state.pending).length, 0);
  assert.ok(manualTodos.some((t) => t.id === 'man-win-99' && t.title === '电脑新建待办' && t.priority === TodoPriority.High));
  assert.ok(!manualTodos.some((t) => t.id === 'man-del-1'));
  assert.ok(localState.done.indexOf('hw-cx-work-888') < 0);

  // 4. Local mutation enqueueing (upsert, delete, flag, schedule)
  recordManualUpsert(state, manualTodos[0], 1797138010000);
  recordManualDelete(state, 'man-win-99', 1797138011000);
  recordLocalFlag(state, 'myday', 'hw-pg-3429099', true, 1797138012000);
  assert.strictEqual(state.pending['manual_todo|man-win-99'].deleted, true);
  assert.strictEqual(state.pending['manual_todo|man-win-99'].baseRev, 13);
  assert.strictEqual(state.pending['local_flag|myday:hw-pg-3429099'].flagEnabled, true);

  // 4.5. Remote schedule (periods-bundle) pull & overview_cards safe skip
  const schedResp = {
    protocol: 1,
    serverRev: 18,
    serverTimeMs: 1797138020000,
    acks: [],
    changes: [
      {
        kind: 'schedule',
        id: 'periods-bundle',
        rev: 17,
        updatedAtMs: 1797138018000,
        updatedBy: 'win-pc',
        deleted: false,
        payload: {
          termStartDate: '2026-09-07',
          periods: [{ period: 1, startTime: '08:10', endTime: '08:55' }]
        }
      },
      {
        kind: 'overview_cards',
        id: 'default',
        rev: 18,
        updatedAtMs: 1797138019000,
        updatedBy: 'win-pc',
        deleted: false,
        payload: { cards: [] }
      }
    ]
  };
  const schedOutcome = applySyncResponse(state, {}, schedResp, manualTodos, localState, 1797138020000);
  assert.strictEqual(schedOutcome.scheduleChanged, true);
  assert.strictEqual(schedOutcome.pulledTermStartDate, '2026-09-07');
  assert.strictEqual(schedOutcome.pulledPeriods.length, 1);
  assert.strictEqual(schedOutcome.pulledPeriods[0].startTime, '08:10');
  assert.strictEqual(state.cursorRev, 18);

  // 4.6. SSE frame parser across split TCP chunks & heartbeat comments
  const sseEvents = [];
  let sseBuf = parseSseBuffer(': ping\n\nevent: connected\ndata: {"serverRev":18,"updatedBy":""}\n\nevent: sync_update\ndata: {"serverRev":', (name, p) => sseEvents.push({ name, p }));
  assert.strictEqual(sseEvents.length, 1);
  assert.strictEqual(sseEvents[0].name, 'connected');
  assert.strictEqual(sseEvents[0].p.serverRev, 18);
  sseBuf = parseSseBuffer(sseBuf + '19,"updatedBy":"win-pc","kinds":["manual_todo"]}\n\n', (name, p) => sseEvents.push({ name, p }));
  assert.strictEqual(sseBuf, '');
  assert.strictEqual(sseEvents.length, 2);
  assert.strictEqual(sseEvents[1].name, 'sync_update');
  assert.strictEqual(sseEvents[1].p.serverRev, 19);
  assert.strictEqual(sseEvents[1].p.updatedBy, 'win-pc');

  // 5. Auth error propagation
  responseCode = 401;
  await assert.rejects(CloudSyncService.checkHealth('https://sync.example.com', token), /HTTP 401：unauthorized/);

  // 6. In-flight local secondary mutation conflict protection
  const conflictState = new CloudSyncLocalState();
  const localItem = new TodoItem();
  localItem.id = 'man-hm-1';
  localItem.kind = TodoKind.Custom;
  localItem.title = '初次本地标题';
  localItem.priority = TodoPriority.Normal;
  const conflictTodos = [localItem];
  const conflictFlags = new LocalState();
  conflictFlags.starred = ['man-hm-1'];
  recordManualUpsert(conflictState, localItem, 1797138020000);
  recordLocalFlag(conflictState, 'star', 'man-hm-1', true, 1797138020000);
  const [, conflictSentTs] = buildSyncRequest(conflictState);

  // User modifies both records locally while request is in flight
  const editedItem = TodoItem.from(localItem);
  editedItem.title = '飞行中本地最新标题';
  conflictTodos[0] = editedItem;
  conflictFlags.starred = [];
  recordManualUpsert(conflictState, editedItem, 1797138025000);
  recordLocalFlag(conflictState, 'star', 'man-hm-1', false, 1797138025000);

  const conflictResp = {
    protocol: 1,
    serverRev: 30,
    serverTimeMs: 1797138026000,
    acks: [],
    changes: [
      {
        kind: 'manual_todo',
        id: 'man-hm-1',
        rev: 29,
        updatedAtMs: 1797138021000,
        updatedBy: 'win-pc',
        deleted: false,
        payload: { title: '远端旧版本标题', dueAtMs: null, remindAtMs: null, priority: 'low', tags: [], note: 'stale' }
      },
      {
        kind: 'local_flag',
        id: 'star:man-hm-1',
        rev: 30,
        updatedAtMs: 1797138022000,
        updatedBy: 'win-pc',
        deleted: false,
        payload: { enabled: true }
      }
    ]
  };
  const conflictOutcome = applySyncResponse(conflictState, conflictSentTs, conflictResp, conflictTodos, conflictFlags, 1797138026000);
  assert.strictEqual(conflictOutcome.manualTodosChanged, false);
  assert.strictEqual(conflictOutcome.localStateChanged, false);
  assert.strictEqual(conflictTodos[0].title, '飞行中本地最新标题');
  assert.strictEqual(conflictFlags.starred.length, 0);
  assert.ok(conflictState.pending['manual_todo|man-hm-1']);
  assert.strictEqual(conflictState.pending['manual_todo|man-hm-1'].baseRev, 29);
  assert.ok(conflictState.pending['local_flag|star:man-hm-1']);
  assert.strictEqual(conflictState.pending['local_flag|star:man-hm-1'].baseRev, 30);

  // 7. Obfuscation whitelist contains critical cloud sync keys
  const obfRules = fs.readFileSync(path.resolve(__dirname, '../entry/obfuscation-rules.txt'), 'utf8');
  for (const prop of [
    'cloudSyncEnabled', 'cloudSyncUrl', 'cloudSyncDeviceId',
    'cursorRev', 'recordRevs', 'serverRev', 'updatedAtMs',
    'manualTodo', 'flagEnabled', 'baseRev', 'dueAtMs', 'remindAtMs'
  ]) {
    assert.ok(new RegExp(`^${prop}$`, 'm').test(obfRules), `obfuscation-rules.txt missing ${prop}`);
  }

  console.log('鸿蒙端自建云同步协议、合并、墓碑删除与本地状态测试通过');
})().catch((error) => { console.error(error); process.exitCode = 1; });
