# 系统架构与模块说明

本文档说明 `UniversityToDo`（`v1.7` / `com.CompanyName.UniversityTodos`）的三端协同架构、项目目录、核心模块边界与数据流。

---

## 1. 三端协同架构图

```text
+-----------------------------------------------------------------------+
|                     HarmonyOS 手机端 (Stage / ArkTS)                    |
|                                                                       |
|  EntryAbility ──▶ AppStore (状态编排 / 业务协调)                        |
|                    ├── 本地持久化: AppDatabase -> RDB + Asset Store     |
|                    ├── 校园平台: ykt / chaoxing / pigai / jw / water    |
|                    │            (含信息门户与 10 分钟 HTTP 双保活)   |
|                    ├── 交互视图: 全站跨页搜索 / 紧凑时间选择器 / 5步向导 |
|                    ├── 系统能力: Live View Kit (SCHEDULE) / Form Kit    |
|                    ├── 后台同步: BackgroundSyncAbility (WorkScheduler)  |
|                    └── 穿戴通信: WatchSyncService (Wear Engine 960B分片)|
+------------------------------+--------------------------+-------------+
                               | HTTPS (可选)              | Wear Engine
                               v                          v
+--------------------------------------+   +----------------------------+
|  自有/统一云服务端 (Push v3 / Sync)  |   | GT6 手表伴随端 (watch/, FA)  |
|  - 云账号审批/头像/设备/离线收件箱/SSE|   | - 当日课程 / 今日待办        |
|  - PUT /v1/devices/:id (AES-256-GCM) |   | - 本地勾选 / 离线快照        |
|  - Poller 轮询平台 & 提醒调度 (UTC+8) |   | - 不存 Cookie / 账密 / Token|
|  - Huawei Push Kit V3 ──────▶ 手机通知|   +----------------------------+
```

---

## 2. 技术栈（零第三方运行时依赖）

- **手机端**：HarmonyOS Stage 模型、ArkTS / ArkUI、Form Kit（桌面小组件）、Live View Kit（课程实况窗）、Work Scheduler（后台定时同步）、Notification Kit & Push Kit、Relational Store（RDB）、Asset Store（敏感凭据安全存储）、Wear Engine。
- **手表端**：HarmonyOS 轻量级 JS/FA 模型（`watch/`，HML / CSS / JS）。
- **服务端**：Node.js 22（CommonJS，零第三方 npm 依赖）+ Docker / Docker Compose。

---

## 3. 项目目录结构

```text
AppScope/                       应用级配置（bundleName、versionCode、versionName、全局资源）
build-profile.json5             工程构建配置与能力声明（Push Kit、Live View Kit）
hvigorfile.ts                   Hvigor 构建入口与本地签名注入脚本
AGENTS.md                       桌面卡片真机兼容约束与协作规则
README.md                       项目总览、用户快速上手与文档导航
HANDOVER.md                     项目验收状态与交接文档
APPGALLERY_REVIEW_NOTES.md      AppGallery 上架审核备注模板
docs/                           开发、架构、实况窗、卡片与手表专项文档
entry/src/main/
  module.json5                  手机端模块配置、权限与组件声明
  ets/
    background/                 BackgroundSyncAbility.ets（WorkScheduler 后台同步入口）
    common/                     DateUtils.ets（本地日期时间工具）
    data/                       AppDatabase.ets、RdbKeyValue.ets、StorageChunks.ets、StorageMigration.ets、SchemaGuard.ets
    entryability/               EntryAbility.ets（主应用生命周期与路由分发）
    form/                       UniversityFormAbility.ets、WidgetData.ets、WidgetModels.ets、pages/
    model/                      Academic.ets、AppSettings.ets、Course.ets、Schedule.ets、TodoItem.ets、Utility.ets
    pages/                      Index.ets（主页面路由与底部导航容器）
    service/                    登录、同步、课表、实况窗、双保活（KeepAliveService.ets）、紧凑时间模型（CompactDateTime.ets）、云账号与推送 v3（CloudAccountService.ets / CloudPushService.ets）、跨端云同步（CloudSyncService.ets）、水电、备份与手表通信服务
    view/                       ArkUI 视图组件（CompactDateTimePicker.ets、OnboardingView.ets 等）与各设置子页面
    viewmodel/                  AppStore.ets（核心状态容器、统一已完成语义与全站跨页搜索编排）
  resources/
    base/profile/               main_pages.json、university_widget.json
    rawfile/                    实况窗专用图标（course_capsule.png 等）
server/                         Docker 云推送服务端（src/*.cjs、test/*.test.cjs、README.md）
watch/                          GT6 手表伴随端独立 JS/FA 工程
Simulation/                     模拟器辅助配置
tests/                          手机端 Node 自动化测试（35 个测试文件）
tools/                          run-tests.cjs、test-runtime.cjs、check-version.mjs
```

---

## 4. 本地存储与迁移机制

核心数据模块位于 `entry/src/main/ets/data/` 与 `entry/src/main/ets/service/`：

- **统一协调**：`AppDatabase.ets` 统一管理应用设置、手动/远端待办、课表、考试与成绩缓存、水电缓存及五平台凭据/会话初始化。
- **RDB 与自动分片**：`RdbKeyValue.ets` 与 `StorageChunks.ets` 为超长键值提供分片落盘与事务保护，避免单条记录过大导致读取异常。
- **迁移与版本守卫**：`StorageMigration.ets` 负责早期 Preferences 数据向 RDB 的无损迁移；`SchemaGuard.ets` 在检测到未知高版本 Schema 时自动切换只读保护模式，避免降级覆盖损坏用户数据。
- **安全存储**：`CredentialStore.ets`（账号密码）与 `SessionStore.ets`（Cookie）均基于 HarmonyOS Asset Store；针对学习通等超长 Cookie，采用安全分片存取以规避单条长度上限。

---

## 5. 五平台认证与安全边界

| 平台标识 | 对应服务 | 账密本机保存 | Cookie 保存 | 登录与同步方式 |
| --- | --- | --- | --- | --- |
| `ykt` | 长江雨课堂 | 支持 | 支持 | 官方网页认证或手动 Cookie；账密不用于直接接口登录 |
| `chaoxing` | 超星学习通 | 支持 | 支持 | 官方网页、直接账密登录（`DirectLoginService`）或手动 Cookie |
| `pigai` | 批改网 | 支持 | 支持 | 官方网页、直接账密登录或手动 Cookie |
| `jw` | 正方教务 | 支持 | 支持 | 官方教务网页填充账密并抓取课表、考试、成绩与执行计划 |
| `water` | 校园统一认证 | 支持 | 支持 | 官方统一认证网页、自动填充或手动 Cookie（用于水费账单与信息门户 `my.zcst.edu.cn`，支持 CAS 无感换票与 10 分钟静默保活） |

**安全边界**：
- 账密仅加密存储在用户设备本机，**绝不上传至云推送服务端**。
- 仅当用户在「设置 → 提醒、实况窗与云推送」主动启用云推送时，才上传已登录平台的 Cookie、Push Token、课表、待办与提醒规则。
- 退出统一认证账号时清除本机与服务端 `water` 会话，但保留本地已缓存的水费账单记录。

---

## 6. 后台同步、备份与云推送契约

- **后台同步（Work Scheduler）**：`BackgroundSyncAbility.ets` 与 `BackgroundSyncService.ets` 注册周期后台任务（默认间隔 30 分钟，系统最短约束 20 分钟），由系统根据电量与网络条件唤醒，同步待办、课表并触发 `AppStore` 刷新课程实况窗阶段切换。
- **本地备份与跨端云同步**：
  - `BackupService.ets` 支持导出/导入跨设备 JSON / ZIP 备份，兼容非敏感课表、待办、设置与水电缓存；导出时严格剥离 Cookie、账密、Push Token 与 API 密钥；导入备份时自动重置本地云同步游标并关闭云同步开关避免误覆盖。
  - `CloudSyncService.ets` 提供可选的自建跨端事项云同步（`/v1/health`、`/v1/sync`），面向 Windows / Android / HarmonyOS 双向同步自建待办（`manual_todo`）与本地勾选/星标/我的一天标记（`local_flag`），支持墓碑删除与 2.5 秒防抖自动续推；同步状态（`cloud_sync_state`）持久化至 RDB，同步 Token（`cloud_sync_token`）仅加密保存于本机 Asset Store。
- **云推送与统一云服务端对齐（`2026-12-19` 基线 / Push v3）**：
  - 调用链：`PushTokenHub` → `AppStore.cloudPushRegistration()` → `CloudPushService` (`PUT/PATCH /v1/devices/:id`) → `server/src/app.cjs` 或主仓统一 `cloud-server` → `AES-256-GCM` 加密存储 → `Poller` 轮询与 UTC+8 调度 → Push Kit V3。
  - `CloudAccountService.ets` 与 `CloudPushService.ets` 已对齐主仓统一云服务端 `cloud-server` 协议：支持云账号注册审批（`/v1/auth/register` / `claim`）、账密登录/配对码/设备治理、个人资料与自定义头像同步（`ETag` 缓存与 `PUT/DELETE` 头像）、`pushEnabled` / `pushCategory` / `pushProfile` 策略、离线通知收件箱增量拉取（`/v1/notifications?since=`）以及 SSE 事件（`notification`、`profile_updated`、`push_token_invalid` 自动续期上报）。
  - 服务端限制：请求体上限 `2 MB`、待办 ≤ `2000` 项、课程 ≤ `500` 项、节次 ≤ `30` 项、完成状态 ID 数组 ≤ `10000` 个；仅含本地待办或课表也可单独启用云推送提醒。
  - 完整部署步骤、环境变量与 HTTP API 定义请参见 [云推送服务端部署与 API 说明](../server/README.md)。
