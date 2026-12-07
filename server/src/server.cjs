const { loadConfig } = require('./config.cjs');
const { DeviceStore } = require('./store.cjs');
const { PlatformClient } = require('./platforms.cjs');
const { HuaweiPushClient } = require('./huawei-push.cjs');
const { UtilityClient } = require('./utilities.cjs');
const { Poller } = require('./poller.cjs');
const { createApp } = require('./app.cjs');

async function main() {
  const config = loadConfig();
  const store = new DeviceStore(config.dataFile, config.encryptionKey);
  await store.initialize();
  const pushClient = new HuaweiPushClient(config.serviceAccount, { testMessage: config.testMessage });
  const platformClient = new PlatformClient();
  const utilityClient = new UtilityClient();
  const poller = new Poller(store, {
    fetch: platformClient.fetch.bind(platformClient),
    fetchElectricity: utilityClient.fetchElectricity.bind(utilityClient),
    fetchWaterBills: utilityClient.fetchWaterBills.bind(utilityClient)
  }, pushClient);
  const server = createApp({ store, poller, apiKey: config.apiKey });
  server.headersTimeout = 15000;
  server.requestTimeout = 30000;
  server.listen(config.port, '0.0.0.0', () => {
    console.log(`University ToDO Push Server 已监听 ${config.port}`);
  });
  poller.start(config.pollIntervalMs);
  let shuttingDown = false;
  const shutdown = async () => {
    if (shuttingDown) return;
    shuttingDown = true;
    setTimeout(() => process.exit(1), 10000).unref();
    const serverClosed = new Promise((resolve) => server.close(resolve));
    server.closeIdleConnections?.();
    await poller.stop();
    await store.writeChain.catch(() => {});
    await serverClosed;
    process.exit(0);
  };
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

main().catch((error) => {
  console.error(`服务端启动失败：${error.message}`);
  process.exit(1);
});
