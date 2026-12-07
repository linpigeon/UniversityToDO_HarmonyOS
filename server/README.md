# 大学事项云推送服务端

服务端按设备保存用户主动上传的 Push Token、平台网页会话、课表、待办、完成状态与提醒规则，定时检查雨课堂、学习通、批改网、电费和水费，并通过 HarmonyOS Push Kit V3 发送新作业、待办截止、每日逾期摘要、上课与下课、电费低余额和水费账单通知。

## 准备

1. 在华为开发者联盟 API Console 为应用所属项目创建“服务账号密钥”，下载 JSON 文件，保存为 `server/service-account.json`。该文件包含私钥，不得提交或分享。容器以 UID 1000 的非 root 用户运行，执行 `chown 1000:1000 server/service-account.json && chmod 400 server/service-account.json`，避免其他本机用户读取，同时允许容器加载密钥。
2. 在 AGC 开通 Push Kit，并申请“工作事项提醒（WORK）”通知消息自分类权益。
3. 安装 Docker 和 Docker Compose。

生成部署密钥：

```bash
openssl rand -hex 32
openssl rand -base64 32
```

复制 `.env.example` 为 `.env`，将第一行替换为至少 32 字符的随机 API 密钥，第二行替换为 `openssl rand -base64 32` 的结果。`HUAWEI_TEST_MESSAGE=true` 仅用于开发测试，正式通知应为 `false`。

## 启动

在 `server` 目录执行：

```bash
docker compose up -d --build
docker compose ps
curl http://127.0.0.1:8080/healthz
```

设备配置和去重状态保存在 `push-data` Docker volume。Push Token、Cookie、水电配置、提醒规则、课表、待办、完成状态和学期开始日期使用 `DATA_ENCRYPTION_KEY` 进行 AES-256-GCM 加密后落盘；只有轮询基线、提醒去重时间和状态元数据以明文保存。请备份密钥并保护数据卷；丢失密钥后无法恢复已保存的会话和调度数据，需要重新启用云推送。账号密码不会上传，也不需要上传。

服务只提供 HTTP。供手机通过互联网访问时，必须放在启用 TLS 的反向代理之后，并限制管理接口的网络暴露。应用中的服务端地址应使用公网 `https://` 地址，路径留空。

## 客户端

1. 按需在各平台官方页面完成登录，只有需要平台同步时才需登录对应平台；仅有本地待办或课表也可以启用云推送。启用前请确保“设置 → 提醒”中的 Push Token 已就绪。
2. 填写服务端地址和 `.env` 中的 API 密钥，点击“启用云推送”。启用即表示明确授权应用把当前 Push Token、已登录平台 Cookie（含教务 `jw` 与统一认证 `water`）、学期、学校 ID、学期开始日期、课表、待办、完成状态和提醒规则上传到该服务端。账号密码不会上传。
3. 重新登录、退出平台或 Push Token 更新后，客户端会同步更新服务端配置。会话过期时在客户端重新登录。
4. 点击“停用云推送”会删除服务端上的该设备记录，不会影响本机平台登录和本地数据。

每个平台第一次成功轮询只建立作业基线，不发送历史作业通知。之后出现的未完成 ID 才发送通知；Push 失败不会把新 ID 标记为已通知，因此下一轮会重试。平台请求失败时保留原基线。关闭“新作业提醒”后仍会更新基线，重新开启不会补发关闭期间的旧作业。

雨课堂、学习通、批改网或统一认证返回“登录态已失效”时，服务端会发送【登录过期】通知。通知按平台和当前 Cookie 去重，发送失败会在下轮重试；重新上传新 Cookie 或平台恢复成功后会重置状态，之后再次过期才会重新提醒。普通网络错误不会触发过期通知。

水电提醒使用独立的基线：电费低于阈值的房间在首次出现时建立低余额名单，只有新进入低余额状态的房间才推送；恢复后再次降低会重新提醒。水费按账单序号、水型和账期去重，仅推送新账单。每项电费或水费提醒使用独立通知卡片，部分推送失败时只重试失败项。

### 提醒调度

- 截止提醒：`notifyDueSoon` 开启时，在截止前 `dueSoonMinutes` 分钟发送；待办自带 `remindAt` 时以它为准。已完成、公告和无截止时间的事项不会提醒。
- 每日逾期摘要：`notifyOverdue` 开启时，在中国时间 `overdueDigestTime` 汇总逾期数量。
- 上课与下课提醒：`classReminderMinutes > 0` 时按提前量发送上课提醒，`0` 只关闭上课提醒；下课提醒始终按课程结束时间发送。周次由 `termStartDate` 计算，遵守起止周、单双周、学期和停用节次。
- 调度使用中国时区 UTC+8，提前 10 分钟前瞻；目标时间过后 30 分钟内仍补发；已成功发送的提醒按 ID 去重，失败项下一轮重试。去重状态保留 45 天且最多 5000 条。

## HTTP API

除 `/healthz` 外均需 `Authorization: Bearer <API_KEY>`。

- `PUT /v1/devices/:id`：注册或更新设备。JSON 字段为 `contractVersion`（`2` 表示包含调度字段）、`pushToken`、`sessions`、`term`、`universityId`，以及可选的 `termStartDate`、`utility`、`reminders`、`todos`、`schedule`、`localState`。`sessions` 仅允许 `ykt`、`chaoxing`、`pigai`、`jw`、`water`；`termStartDate` 为 `YYYY-MM-DD` 或空字符串；请求体上限 2 MB，最多 2000 条待办、500 门课程和 30 个节次。`utility` 可包含 `electricityAccount`、`electricityLowThreshold`、`notifyElectricityLowBalance`、`notifyWaterBill`；`reminders` 可包含 `notifyOnNewHomework`、`notifyDueSoon`、`dueSoonMinutes`、`notifyOverdue`、`overdueDigestTime`、`classReminderMinutes`。旧版客户端未提交的字段会保留服务器已有配置，全新设备则使用默认值。
- `GET /v1/devices/:id`：查看轮询状态，不返回 Token、Cookie、课表、待办或完成状态。
- `POST /v1/devices/:id/poll`：立即轮询一次。
- `DELETE /v1/devices/:id`：删除设备及其加密会话。

## 验证

```bash
npm test
docker build -t university-todos-push .
```

雨课堂、学习通、批改网使用网页端非公开接口，站点调整、验证码、风控或会话过期都可能使轮询失败。真实账号与真实 Push Token 的端到端投递仍需部署者验证。
