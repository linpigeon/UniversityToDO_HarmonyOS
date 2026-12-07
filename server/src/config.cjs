const fs = require('node:fs');

function required(value, name, minimumLength = 1) {
  if (typeof value !== 'string' || value.trim().length < minimumLength) {
    throw new Error(`${name} 未配置或长度不足`);
  }
  return value.trim();
}

function booleanValue(value, fallback) {
  if (value === undefined || value === '') return fallback;
  return value === 'true' || value === '1';
}

function loadServiceAccount(env) {
  if (env.HUAWEI_SERVICE_ACCOUNT_JSON) {
    return JSON.parse(env.HUAWEI_SERVICE_ACCOUNT_JSON);
  }
  const path = required(env.HUAWEI_SERVICE_ACCOUNT_PATH, 'HUAWEI_SERVICE_ACCOUNT_PATH');
  return JSON.parse(fs.readFileSync(path, 'utf8'));
}

function loadConfig(env = process.env) {
  const serviceAccount = loadServiceAccount(env);
  for (const field of ['project_id', 'key_id', 'private_key', 'sub_account']) {
    required(serviceAccount[field], `服务账号 ${field}`);
  }
  const encryptionKey = Buffer.from(required(env.DATA_ENCRYPTION_KEY, 'DATA_ENCRYPTION_KEY', 32), 'base64');
  if (encryptionKey.length !== 32) throw new Error('DATA_ENCRYPTION_KEY 必须是 32 字节的 Base64');
  const pollMinutes = Number(env.POLL_INTERVAL_MINUTES || 5);
  if (!Number.isFinite(pollMinutes) || pollMinutes < 1 || pollMinutes > 1440) {
    throw new Error('POLL_INTERVAL_MINUTES 必须在 1–1440 之间');
  }
  const port = Number(env.PORT || 8080);
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('PORT 无效');
  return {
    port,
    dataFile: env.DATA_FILE || '/data/devices.json',
    apiKey: required(env.API_KEY, 'API_KEY', 32),
    encryptionKey,
    pollIntervalMs: Math.round(pollMinutes * 60000),
    serviceAccount,
    testMessage: booleanValue(env.HUAWEI_TEST_MESSAGE, false)
  };
}

module.exports = { loadConfig };
