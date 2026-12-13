# GT6 手表伴随端配置与开发指南

`watch/` 是位于本仓库内的华为 GT 系列轻量级智能穿戴独立 JS/FA 工程，与手机端 Stage 工程共享同一应用包名 `com.CompanyName.UniversityTodos`。

---

## 1. 功能范围与数据边界

- **手表端功能**：展示当前正在上及今日后续课程、今日待办列表、支持本地完成勾选、手动刷新以及断连时的离线快照保留。
- **数据安全边界**：手机端仅下发精简后的课程与待办摘要（`WatchSnapshot`），**绝不同步任何平台 Cookie、账号密码或 Push Token**。
- **勾选语义**：手表端的待办勾选与手机端本地完成状态语义一致，仅更新本地视图并回传手机端同步记录，不直接修改远端校园平台作答状态。

---

## 2. 通信与分片机制

手机端通信核心位于 [WatchSyncService.ets](../entry/src/main/ets/service/WatchSyncService.ets)，手表端页面与通信逻辑位于 [wear-lite.js](../watch/entry/src/main/js/MainAbility/pages/wear-lite.js)：

- **自动静默注册**：手机端启动后自动静默注册 Wear Engine P2P 监听，无需先手动打开手表应用。
- **960B UTF-8 安全分片**：当编码后的快照数据超过 `WATCH_MAX_MESSAGE_BYTES`（960 字节）时，`encodeWatchPackets` 会按 UTF-8 及 JSON 转义后的实际字节预算自动切片并封装为 `WatchChunkPacket`，保证多字节中文与 Emoji 不被截断；手表端接收后按包序号无感重组（含乱序包兼容，对应单测 `tests/watch-sync.test.cjs`）。
- **离线快照**：手机不可达或同步失败时，手表保留并标注上一次成功同步的快照。

---

## 3. 真机联调一次性配置（5 步）

1. **AGC 开通 Wear Engine**：在 AppGallery Connect 为 `com.CompanyName.UniversityTodos` 申请并启用 **Wear Engine** 服务，并确认 [entry/src/main/module.json5](../entry/src/main/module.json5) 的 `metadata` 中已配置有效的 `client_id`。
2. **运动健康配对**：确保手机与 GT6 手表已在「华为运动健康」App 中完成配对连接，并同意 Wear Engine 所需授权。
3. **提取双边 SHA256 指纹**：分别获取手机端与手表端签名证书的 SHA256 指纹，去除冒号转为 **64 位连续十六进制字符串**。
4. **应用内互填指纹**：
   - 手机端进入 **「设置 → 穿戴设备」**，填写手表端证书指纹；
   - 手表端进入 **「连接 / 设置」** 页（`pages/settings/settings.hml`），填写手机端证书指纹，保存并触发同步。
5. **分别构建并安装双端 HAP**：仅安装手机 HAP 不会自动部署手表端，必须分别构建安装 `entry` 与 `watch` 模块（构建命令参见 [开发与构建指南](development.md)）。
