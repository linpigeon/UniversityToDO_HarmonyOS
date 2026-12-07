# 大学事项 HarmonyOS 项目交接文档

> 整理日期：2026-12-07  
> 当前应用版本：`1.6.2`（`versionCode: 10602`）  
> 包名：`com.CompanyName.UniversityTodos`  
> 当前分支：`integration/max-yang-ui`

## 1. 接手后先读

本项目目前包含手机端、GT6 手表端和自建云推送服务端。近期已经完成 HarmonyOS 原生界面与沉浸光感改版、真机推送验收，以及 `REVIEW_ISSUES.md` 中全部 13 项审查缺陷与技术债修复（2026-12-07），但代码尚未形成干净的提交基线。

接手时最重要的注意事项：

1. **当前工作区有大量未提交修改和未跟踪文件，禁止直接 reset、clean 或覆盖。**
2. 当前分支 HEAD 仍停留在 `80ce7ef docs: add project readme`，绝大多数新功能都在未提交工作区中。
3. `server/`、`tests/`、`tools/`、`watch/` 以及多个 ArkTS 文件目前仍是未跟踪状态，必须一并纳入后续版本管理，不能只提交已修改文件。
4. 已删除旧后台代理提醒、日历提醒及其相关服务文件，不要从旧分支恢复这些实现。
5. 课程实况窗代码和预览入口已完成，但真机当前没有实况窗权益及系统入口，**实况窗尚未完成真机显示验收**。
6. 华为 Push Kit 已完成真实服务端到手机的通知验收，不能用“未验证推送”概括当前状态。

项目内另有 `AGENTS.md`，其中记录了桌面卡片真机兼容约束。修改卡片前必须阅读。

---

## 2. 当前功能概况

### 2.1 手机端

- 我的一天、计划内、作业、公告、已完成和全部事项。
- 手动待办的新建、编辑、删除、优先级、标签、截止时间和自定义提醒时间。
- 雨课堂、学习通、批改网的作业与公告同步。
- 学习通网课任务点统计。
- 正方教务课表网页导入、CSV/TSV 文本导入、手动课程编辑。
- 周课表、十二节次、单双周、起止周、学期第一周周一计算。
- 教务考试、成绩、专业执行计划、学分、加权绩点和平均分缓存。
- 完美校园宿舍电费、低余额提醒。
- 学校统一认证水费、本学期与往期账单。
- ZIP 数据备份与恢复，敏感会话默认不进入备份。
- 浅色、深色、跟随系统、毛玻璃、自定义壁纸。
- 两类桌面卡片：今日课程、大学事项。
- GT6 手表端今日课程和待办同步。
- 华为 Push Kit 云端提醒。
- Live View Kit 课程实况窗，当前受 AGC 权益阻塞。

### 2.2 云推送服务端

服务端位于 `server/`，使用 Node.js 22、CommonJS 和 Docker，无第三方运行时 npm 依赖。

支持：

- 定时轮询雨课堂、学习通、批改网。
- 新作业 Push 通知。
- 待办截止提醒。
- 每日逾期摘要。
- 上课前和下课提醒。
- 电费低余额与水费新账单提醒。
- 雨课堂、学习通、批改网、统一认证 Cookie 过期提醒。
- 每个设备独立基线、成功去重、失败重试。
- 课表、待办、完成状态、提醒规则和 Cookie 的加密存储。

### 2.3 GT6 手表端

`watch/` 是独立轻量 JS/FA 工程，与手机端使用相同包名。

当前提供：

- 当前及后续课程。
- 今日待办。
- 本地完成勾选。
- 手动刷新和离线快照。

手表端不会接收平台 Cookie、账密或 Push Token。Wear Engine 真机联调仍需要 AGC Client ID、双边证书指纹和手表端安装。

---

## 3. 技术栈与工程结构

### 3.1 手机端

- HarmonyOS Stage 模型。
- ArkTS / ArkUI。
- Form Kit 桌面卡片。
- Work Scheduler 后台数据同步。
- Notification Kit 系统通知。
- Push Kit 远程推送。
- Live View Kit 课程实况窗。
- Relational Store + Preferences 迁移。
- Asset Store 安全存储会话和账密。

### 3.2 目录说明

```text
AppScope/                       应用包名、版本和全局资源
entry/src/main/ets/
  background/                  后台同步 Extension
  common/                      日期等通用工具
  data/                        RDB、迁移、分块和本地持久化
  entryability/                手机应用入口
  form/                        单 FormAbility、卡片数据和页面
  model/                       设置、待办、课表、成绩和水电模型
  pages/                       主页面与导航容器
  service/                     登录、同步、推送、实况窗等业务服务
  view/                        ArkUI 页面组件
  viewmodel/AppStore.ets       手机端核心业务编排
entry/src/main/resources/       图标、卡片配置、图片和字符串
server/
  src/app.cjs                  HTTP API、注册校验
  src/store.cjs                设备数据加密存储和状态恢复
  src/platforms.cjs            雨课堂、学习通、批改网客户端
  src/utilities.cjs            电费和水费客户端
  src/reminders.cjs            截止、逾期、上课和下课调度
  src/poller.cjs               轮询、过期检测、推送与去重
  src/huawei-push.cjs          Push Kit V3 请求和 JWT
  src/config.cjs               环境配置读取
  src/server.cjs               服务端入口
  test/                        Node 原生测试
  compose.yaml                 Docker Compose 配置
  Dockerfile                   生产镜像
watch/                         GT6 轻量工程
tests/                         手机端 Node 测试
tools/run-tests.cjs             手机端测试统一入口
AGENTS.md                      卡片约束和验收规则
README.md                      基础使用文档
HANDOVER.md                    本文档
```

---

## 4. 账号、账密和 Cookie 设计

### 4.1 支持的平台

| 平台标识 | 用途 | 账密保存 | Cookie 保存 | 登录方式 |
| --- | --- | --- | --- | --- |
| `ykt` | 长江雨课堂 | 支持 | 支持 | 官方页面或手动 Cookie；账密不用于直接接口登录 |
| `chaoxing` | 学习通 | 支持 | 支持 | 官方页面、直接账密登录或手动 Cookie |
| `pigai` | 批改网 | 支持 | 支持 | 官方页面、直接账密登录或手动 Cookie |
| `jw` | 正方教务 | 支持 | 支持 | 官方教务页面填充账密并导入数据 |
| `water` | 学校统一认证 | 支持 | 支持 | 官方页面、自动填充账密或手动 Cookie |

关键实现：

- `entry/src/main/ets/service/CredentialStore.ets`：账密不可为空、平台白名单、加密读写。
- `entry/src/main/ets/service/SessionStore.ets`：Cookie 分片存储，单片和总量有限制。
- `entry/src/main/ets/data/AppDatabase.ets`：统一初始化五个平台的会话和凭据状态。
- `entry/src/main/ets/view/AccountLoginView.ets`：雨课堂、学习通、批改网、统一认证共用登录界面。
- `entry/src/main/ets/view/JwImportView.ets`：教务账密管理和官方页面导入。
- `entry/src/main/ets/view/WaterWebView.ets`：水费页面读取和统一认证。
- `entry/src/main/ets/view/SettingsView.ets`：平台账号卡片，包含“学校统一认证”。

### 4.2 安全边界

- 账密只保存在本机安全存储中，用于直接登录或官方页面填充。
- **账密不会上传到云推送服务端。**
- 只有用户主动启用云推送后，Cookie 才会上传。
- 退出统一认证会清除本机会话并同步服务端，但保留水费缓存。
- 雨课堂本地同步发现登录态失效时会清理失效会话；服务端独立轮询发现过期时会推送提醒。

### 4.3 待完成的界面验收

统一认证已经并入“设置 → 账号”，代码支持账密和 Cookie，但以下操作仍应在真机逐项验收：

1. 官方页面登录后保存会话。
2. 手动 Cookie 登录。
3. 保存账密后返回官方页面自动填充。
4. 验证码场景。
5. 退出后本机和服务端会话均清理，水费缓存仍保留。

---

## 5. 云推送架构与数据契约

### 5.1 调用链

```text
PushTokenHub 获取/监听 Push Token
  → AppStore.cloudPushRegistration() 组装注册数据
  → CloudPushService  PUT /v1/devices/:id
  → server/app.cjs 校验
  → server/store.cjs AES-256-GCM 加密保存
  → Poller 定时轮询和提醒调度
  → HuaweiPushClient 调用 Push Kit V3
  → 华为推送服务
  → 手机系统通知
```

客户端核心文件：

- `entry/src/main/ets/service/PushTokenHub.ets`
- `entry/src/main/ets/service/CloudPushService.ets`
- `entry/src/main/ets/viewmodel/AppStore.ets`

### 5.2 注册契约

当前 `contractVersion = 2`，请求体上限 2 MB。

主要字段：

- `pushToken`
- `sessions`：仅允许 `ykt`、`chaoxing`、`pigai`、`jw`、`water`
- `term`
- `universityId`
- `termStartDate`
- `utility`
- `reminders`
- `todos`
- `schedule`
- `localState`

服务端限制：

- 待办最多 2000 项。
- 课程最多 500 项。
- 节次最多 30 项。
- 完成状态各数组最多 10000 个 ID。
- 旧客户端未提交的新字段时保留服务端原值。

仅有本地待办或课表、没有平台登录，也允许启用云推送。

### 5.3 调度语义

`server/src/reminders.cjs` 使用中国时区 UTC+8：

- 截止提醒默认提前 60 分钟，可由设置修改；`remindAt` 优先。
- 公告、已完成、无截止事项不生成截止提醒。
- 每日逾期摘要默认 08:00。
- 上课提醒默认提前 15 分钟。
- `classReminderMinutes = 0` 只关闭课前提醒，下课提醒仍保留。
- 课程周次按 `termStartDate` 所在周的周一划分。
- 遵守课程起止周、单双周、学期和停用节次。
- 调度提前 10 分钟前瞻，目标时间过后 30 分钟内允许补发。
- 成功发送的提醒按 ID 去重，失败项下轮重试。
- 去重记录保留 45 天，最多 5000 条。

作业与水电采用不同基线：

- 第一次成功轮询只建立基线，不推送历史作业或历史账单。
- 关闭“新作业提醒”仍更新基线，重新开启时不补发关闭期间的旧作业。
- 电费只提醒新进入低余额状态的房间，恢复后再次降低可重新提醒。

### 5.4 Cookie 过期通知

`server/src/poller.cjs` 根据平台返回的“登录态已失效”识别过期，不使用普通 HTTP 503 等网络错误作为过期依据。

状态字段位于每个平台的 `sources` 中：

- `sessionExpired`
- `sessionExpiryNotifiedAt`

行为：

1. 检测到过期后发送 `【登录过期】平台名`。
2. 同一 Cookie 成功通知后不在每轮重复提醒。
3. 推送失败不写通知时间，下轮重试。
4. 上传新 Cookie 或平台恢复成功后重置状态。
5. 后续再次过期才重新通知。
6. 普通网络故障不会触发过期通知。

---

## 6. 当前服务端部署状态

当前部署主机别名：`linwebserver`。

已核对的运行信息：

```text
容器：university-todos-push-test
状态：healthy
端口：127.0.0.1:18080 -> 容器 8080
健康接口：http://127.0.0.1:18080/healthz
返回：{"ok":true}
数据卷：university-todos-push-test-data
```

远程只读检查示例：

```bash
ssh linwebserver "docker ps --filter name=university-todos-push-test"
ssh linwebserver "curl --fail --silent --show-error http://127.0.0.1:18080/healthz"
ssh linwebserver "docker logs --tail 100 university-todos-push-test"
```

注意：

- 手机不能访问远程主机的 `127.0.0.1:18080`，客户端应使用已配置的公网 HTTPS 反向代理地址。
- 公网地址、API 密钥和签名材料不写入本文档。
- 不要把 `.env`、`service-account.json` 或数据卷内容提交到仓库。
- 生产镜像只复制 `package.json` 和 `src/`，不包含测试文件，因此容器内执行测试可能显示 `0 tests`。测试应在源码目录运行。

---

## 7. 已完成的真机推送验收

已进行真实调用，不只是单元测试：

1. 远程容器健康检查通过。
2. 容器内确认已部署 Cookie 过期检测新代码。
3. 服务端存在两台注册设备。
4. 分别向两台设备发送“云推送验收”通知，Push Kit 返回成功。
5. 使用独立临时设备记录和无效雨课堂 Cookie 调用真实平台轮询：
   - 正确识别登录态失效；
   - 成功发送过期通知；
   - 无 Push 错误；
   - 临时设备记录随后删除。
6. 真机锁屏截图已确认收到并显示：
   - `【截止提醒】云推送验收`
   - `【登录过期】统一认证`

因此，**服务端 → 华为 Push Kit → 真机通知展示链路已验收通过**。

尚未单独用真实有效 Cookie 完成“过期后重新登录恢复”的真机端到端回归；该恢复和重置逻辑目前有自动化测试覆盖。

---

## 8. 课程实况窗现状与阻塞项

### 8.1 已实现样式

文件：

- `entry/src/main/ets/service/CourseLiveViewService.ets`
- `entry/src/main/ets/service/CourseTimeline.ets`

三种状态：

| 状态 | 胶囊 | 卡片内容 |
| --- | --- | --- |
| 课前 `upcoming` | 蓝色倒计时 | 即将上课、课程名、时间、地点、距离上课时长 |
| 课中 `current` | 绿色正向计时 | 上课中、起止时间、地点、已进行时长、进度条 |
| 下课 `after` | 绿色文字“已下课” | 课程结束信息，保留一段时间后停止 |

触发范围：

- 课中立即显示。
- 下课后 10 分钟内显示结束状态。
- 非课中时，下一节课在 2 小时内才显示课前倒计时。
- 点击实况窗使用 WantAgent 返回课表。

### 8.2 预览入口

位置：

```text
设置 → 提醒 → 课程实况窗 → 预览课中样式（约 5 分钟）
```

实现位于 `AppStore.previewCourseLiveView()`：

- 使用虚拟课程“信号与系统”。
- 不修改真实课表。
- 预览期间暂停真实课程时间线覆盖。
- 约 5 分钟后恢复真实课程状态。
- 按钮必须使用明确的 `width('100%')` 和 `height(44)`，不要复用横向 `layoutWeight(1)` 按钮，否则滚动容器中可能不显示。

### 8.3 当前真机阻塞

真机应用信息和通知管理页面均没有“实况窗”入口。普通通知已经开启，但系统没有为当前签名包提供实况窗开关。

因此当前状态是：

- 预览按钮已经显示。
- 点击后提示“实况窗未开启”。
- **尚未看到真实课中胶囊或卡片。**
- 需要在 AGC 为当前包名申请 Live View／实况窗权益，场景覆盖代码中的 `event: 'TIMER'`。
- 权益通过后必须重新申请 Profile，并用新 Profile 重签 HAP。
- 重签安装后再检查系统是否出现实况窗开关。

相关错误：

- `1003500004`：应用实况窗开关未开启。
- `1003500005`：实况窗权益未开通或签名 Profile 未包含权益。

仅在 `module.json5` 添加普通权限不能绕过 AGC 权益要求。

---

## 9. 本地存储、后台同步与备份

### 9.1 本地存储

- `AppDatabase.ets` 统一协调设置、待办、课表、成绩、水电和会话。
- `RdbKeyValue.ets`、`StorageChunks.ets` 负责 RDB 与分块。
- `StorageMigration.ets`、`SchemaGuard.ets` 负责旧 Preferences 数据迁移和未来版本只读保护。
- Cookie 和账密使用 Asset Store。
- 高版本未知 Schema 不直接覆盖，避免降级破坏数据。

### 9.2 后台同步

`BackgroundSyncService.ets` 使用 Work Scheduler：

- 设置默认 30 分钟。
- 系统后台最短按 20 分钟注册。
- 实际执行时间由系统决定，不保证严格准点。
- 后台同步用于平台数据更新；定时提醒主要由云推送服务端负责。

### 9.3 备份

- ZIP 备份包含设置、待办、课表、成绩和水电缓存等非敏感数据。
- 默认不包含 Cookie、账密、Push Token 和 API 密钥。
- 已删除的旧 `reminder_state` 不再写入或恢复。

---

## 10. 桌面卡片约束

以下约束来自实际真机问题，必须遵守：

1. 使用单个 `UniversityFormAbility`，在一个 profile 中配置课程和待办两个页面。
2. **禁止恢复多个 FormExtensionAbility。**
3. 禁止在卡片生命周期中调用 `formProvider.getFormRect`，包括通过异步或定时器间接调用。
4. 卡片 UI 只能依赖零 Kit 的纯展示模型 `WidgetModels.ets`。
5. 卡片页面不得引入 `AppDatabase`、Preferences、AssetStore 等。
6. 动态卡片交互使用 `postCardAction`，不使用 `FormLink`。
7. Form `ListItem` 按现有内联结构实现，不随意改为其他容器。
8. DevEco 热更新产物可能缺少 `ets/widgets.abc`，交付前必须执行普通 `assembleHap`。
9. 最终 HAP 必须包含 `ets/widgets.abc` 和两个 form 页面，并确认 `SignHap` 成功。

卡片修改后的检查：

```bash
unzip -l entry/build/default/outputs/default/entry-default-signed.hap \
  'ets/widgets.abc' 'ets/widget/component_collection.json'
```

并在 `entry/src/main/ets` 搜索 `getFormRect`，结果必须为 0。

---

## 11. 构建、测试和安装

以下命令适用于当前 Windows + Git Bash 环境。

### 11.1 手机端测试

```bash
cd /d/Project/UniversityToDO_HarmonyOS
PATH="/d/DevEco Studio/tools/node:$PATH" \
DEVECO_SDK_HOME='D:\DevEco Studio\sdk' \
node tools/run-tests.cjs
```

当前结果：**28 个测试文件全部通过**。

### 11.2 服务端测试

```bash
cd /d/Project/UniversityToDO_HarmonyOS/server
PATH="/d/DevEco Studio/tools/node:$PATH" node --test test/*.test.cjs
```

当前结果：**58 项测试全部通过**。

覆盖：

- 注册校验、旧契约兼容与可选设备级 `deviceKeys` 隔离鉴权。
- 敏感数据 AES-256-GCM 设备 ID AAD 绑定加密（兼容 v1 旧密文）和重启恢复。
- 作业、水电基线与批量单次 `flush()` 落盘。
- 有限并发轮询池、部分推送成功与失败重试。
- Push Kit V3 请求体、429/5xx 退避重试与 `80300007` 无效 Token 冷却节流。
- 截止、逾期、上课、下课和中国时区。
- Cookie 过期通知去重、恢复和普通网络错误排除。

### 11.3 完整 HAP 构建

```bash
cd /d/Project/UniversityToDO_HarmonyOS
PATH="/d/DevEco Studio/tools/node:$PATH" \
DEVECO_SDK_HOME='D:\DevEco Studio\sdk' \
node "/d/DevEco Studio/tools/hvigor/bin/hvigorw.js" \
  --mode module -p product=default assembleHap --no-daemon --no-incremental
```

当前结果：`BUILD SUCCESSFUL`，`SignHap` 成功。

产物：

```text
entry/build/default/outputs/default/entry-default-signed.hap
```

### 11.4 当前 HDC 路径和设备

当前 DevEco 自带 HDC：

```text
D:\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe
```

近期真机地址：`192.168.3.10:43421`，模拟器：`127.0.0.1:5555`。端口可能变化，不要当作永久配置。

```bash
HDC="/d/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"
"$HDC" list targets
"$HDC" tconn 192.168.3.10:43421
"$HDC" -t 192.168.3.10:43421 install -r \
  entry/build/default/outputs/default/entry-default-signed.hap
```

覆盖安装后如果界面未变化：

```bash
"$HDC" -t 192.168.3.10:43421 shell aa force-stop com.CompanyName.UniversityTodos
"$HDC" -t 192.168.3.10:43421 shell aa start \
  -b com.CompanyName.UniversityTodos -a EntryAbility
```

真机锁屏时 `aa start` 可能返回 `10106102`，需要先解锁。

---

## 12. 服务端重新部署

在 `server/` 准备：

- `.env`：参考 `.env.example`。
- `service-account.json`：AGC 服务账号密钥。
- 有效的 `API_KEY` 和 32 字节 Base64 `DATA_ENCRYPTION_KEY`。
- 正式环境设置 `HUAWEI_TEST_MESSAGE=false`。

标准启动：

```bash
docker compose up -d --build
docker compose ps
curl http://127.0.0.1:8080/healthz
```

当前远程环境使用自定义容器名和 `18080` 映射，部署时以服务器现有 Compose 配置为准，不要直接覆盖。

公网访问必须：

- 使用 HTTPS 反向代理。
- 保护 API 管理接口。
- 保护 Docker 数据卷和加密密钥。
- 密钥丢失后无法恢复已加密 Cookie 和调度数据。

---

## 13. 当前验证状态汇总

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 手机端自动测试 | 通过 | 28 个测试文件（`tools/run-tests.cjs`） |
| 服务端自动测试 | 通过 | 58 项测试（`server/test/*.test.cjs`） |
| HarmonyOS 原生界面与沉浸光感 | 已完成 | 原生毛玻璃、`glassBlurOptions` 规范、底部导航与设置页分组 |
| `REVIEW_ISSUES.md` 全部 13 项修复 | 已完成 | 安全隔离、数据一致性、服务端协同、性能优化、手表协议与文档同步 |
| HAP 完整构建和签名 | 通过 | `entry-default-signed.hap`（含 `ets/widgets.abc` 与双卡片页面） |
| 真机覆盖安装 | 通过 | 原有配置保留 |
| Push Kit 服务账号和真实发送 | 通过 | 两台注册设备均返回成功 |
| 真机通知展示 | 通过 | 锁屏截图已确认 |
| 雨课堂无效 Cookie 过期检测 | 通过 | 临时设备真实轮询验证，已清理 |
| 统一认证过期通知 | 通过 | 真机已显示 |
| 新 Cookie 恢复后重置 | 自动测试通过 | 尚需真实账号端到端复核 |
| 统一认证账号入口 | 代码完成 | 登录、填充、退出仍需真机逐步验收 |
| 课程实况窗预览入口 | 已显示 | 固定尺寸按钮已修复 |
| 课程实况窗真实显示 | 未完成 | AGC 权益和 Profile 阻塞 |
| GT6 手表真机联调 | 未在本轮验收 | 需要 Wear Engine 配置 |

---

## 14. 已知问题与后续优先级

### P0：保存当前工作区基线

- 审查全部未提交和未跟踪文件。
- 先提交当前可构建、已测试的完整功能基线，再进行新重构。
- 不要遗漏 `server/`、`tests/`、`tools/`、`watch/` 和资源目录。
- 不要提交签名、令牌、Cookie、`.env`、服务账号或构建产物。

### P1：完成 Live View 权益和真机验收

1. AGC 开通实况窗权益，匹配 `SCHEDULE`。
2. 重新签发 Profile 并替换签名配置。
3. 完整构建并安装。
4. 开启系统实况窗开关。
5. 点击课中预览，验收状态栏胶囊、通知中心、锁屏和点击返回课表。
6. 再验收真实课前、课中、下课三种时间线。

### P2：统一认证界面端到端验收

按第 4.3 节逐项操作，特别检查：

- 账密填充时 Web 页面已经加载。
- 多域名 Cookie 恢复和清理。
- 过期通知后重新登录，服务端状态是否重置。
- 水费账单读取不受账号退出影响。

### P3：文档和配置收尾（已同步）

- 根 `README.md` 与本文档已于 2026-12-07 同步修订，移除过时的 Calendar / Preferences / `watch/entry/src/main/res/` 表述，并补充手表分片协议、静默监听与最新测试统计口径。
- Wear Engine 联调前请核对 `entry/src/main/module.json5` 中的 `metadata.client_id` 与当前 AGC 项目及签名 Profile 匹配。

### P4：外部平台兼容性

雨课堂、学习通、批改网、教务、统一认证和完美校园使用网页端或非公开接口：

- 页面结构变化、风控、验证码和接口调整都可能导致同步失败。
- 修改解析器时应保留原缓存，不要把网络或格式错误一律当作空数据。
- 不要用真实 Cookie 写测试或日志。

---

## 15. 常见问题排查

### 安装提示 `9568320: no signature file`

HAP 未签名。配置 DevEco 签名或 `signing.local.json`，确保构建日志包含 `SignHap`，安装 `entry-default-signed.hap` 而不是 unsigned 包。

### 卡片白屏或缺少页面

不要直接使用热更新产物交付。执行普通完整 `assembleHap`，检查 HAP 中存在 `ets/widgets.abc` 和两个 form 页面。

### Push Token 未就绪

检查：

- AGC Push Kit 是否开通。
- 包名和签名 Profile 是否匹配。
- 网络是否正常。
- 系统通知是否允许。
- 在“设置 → 提醒”刷新 Push Token。

### 云端配置同步失败

检查：

- 客户端是否使用公网 HTTPS，而不是远程主机的 loopback 地址。
- API 密钥是否至少 32 字符且与服务端一致。
- 设备 ID 是否符合接口限制。
- 请求体是否超过 2 MB。
- 远程容器和数据卷是否正常。

### 实况窗提示未开启

先看系统是否存在实况窗入口。如果应用信息和通知管理都没有该入口，优先检查 AGC 权益及 Profile，不要反复只调 UI。

### Cookie 过期通知反复出现

检查：

- 客户端是否持续上传同一个失效 Cookie。
- 重新登录后 Cookie 是否真的发生变化。
- 平台请求是否成功，成功后会重置过期状态。
- 不要通过简单增加时间间隔掩盖状态未重置的问题。

---

## 16. 安全交接清单

交接给下一位开发者时，应通过安全渠道单独传递，而不是写入 Git 或本文档：

- AGC 项目访问方式。
- 实况窗权益申请状态。
- Push Kit 服务账号密钥。
- 签名证书、Profile 和密码。
- 云推送公网地址和 API 密钥。
- `DATA_ENCRYPTION_KEY` 备份。
- 服务器 SSH 和反向代理配置。
- 测试账号和重新登录方式。

禁止在日志、测试、截图或文档中输出：

- 完整 Push Token。
- Cookie。
- 平台账密。
- API 密钥。
- AGC 私钥。
- 签名密码。

---

## 17. 建议的下一轮工作流程

1. 阅读 `AGENTS.md`、本文档和 `server/README.md`。
2. 备份当前工作区，不要清理未跟踪文件。
3. 再跑一次手机端 28 组、服务端 58 项测试和完整 HAP 构建。
4. 形成可回溯的 Git 提交基线。
5. 优先完成 AGC 实况窗权益和 Profile 更新。
6. 真机验收实况窗三种状态。
7. 真机验收统一认证登录、过期、重新登录和退出。
8. 最后再做 UI 或存储层的新重构，避免把当前可用推送链路改坏。
