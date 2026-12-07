# UniversityToDO_HarmonyOS 代码审查问题与技术债跟踪清单

> 本文档汇总前期全仓代码审查（2026-12-01 / 12-06）中**已修复并验证的缺陷摘要**，以及**尚未修复的遗留缺陷与技术债清单**，供后续迭代按优先级跟踪处理。

---

## 第一部分：已修复并验证的问题速查（2026-12-01 / 12-06）

### 一、P0 阻断级问题（8 项，已全部修复）

| 序号 | 模块 | 问题描述 | 修复摘要 |
| --- | --- | --- | --- |
| 1 | 后台同步上下文 | 后台同步任务/扩展生命周期上下文传递与生命周期管理异常，存在空上下文或并发失效风险 | 规范后台同步上下文获取与传递路径，确保无 UI 上下文场景安全执行 |
| 2 | 卡片路由 `params` 解析 | 桌面卡片点击触发 `postCardAction` 时路由 `params` 解析不完整或类型校验缺失 | 统一在入口 Ability 解析并校验卡片路由参数，安全落入对应页签与事项 |
| 3 | `SyncLockService` 并发锁 | 多入口同步缺乏互斥锁保护，并发刷新易导致状态竞态与重复请求 | 引入 `SyncLockService` 互斥锁机制串行化同步流程 |
| 4 | `BackupService` 备份安全 | 备份包存在明文凭据残留风险，且导入阶段缺少 ZIP 结构/路径校验 | 剥离敏感明文凭据并补齐导入 ZIP 文件完整性与安全校验 |
| 5 | 服务端 `water` 退出清除 | 用户退出或清除水费配置后，服务端仍保留对应会话/订阅态 | 退出流程同步清理服务端 `water` 关联状态与缓存 |
| 6 | `compose.yaml` 网络暴露 | 服务容器默认绑定 `0.0.0.0`，将内部服务端口直接暴露至公网/局域网 | 将 `compose.yaml` 端口绑定收敛至 `127.0.0.1` |
| 7 | 服务端优雅停机 | 进程收到 `SIGINT`/`SIGTERM` 时未等待在途轮询/请求与落盘完成即退出 | 实现优雅停机信号处理，等待轮询与存储写入安全收尾 |
| 8 | `hvigorfile.ts` 去硬编码 | 构建脚本存在本机绝对路径或环境相关硬编码 | 移除硬编码路径，改为标准环境/工程相对配置 |

### 二、核心 P1 / P2 问题（已修复）

- **教务与数据安全**：
  - 修复考试成绩同步与合并过程中的重复记录问题（考试成绩去重）。
  - 移除 `jw` 教务凭据/会话向云推送服务端的上传逻辑，收敛云端暴露面。
- **实况窗与桌面卡片**：
  - 修复实况窗切换刷新闪屏及课间/上课优先级判定偏差。
  - 修复卡片 `updateDuration: 1` 配置、卡片本地状态持久化及 `hideLocallyDone` 过滤逻辑。
  - 严格遵守单 `UniversityFormAbility` + 多 form 页面架构并禁绝 `getFormRect` / `FormLink`。
- **ArkUI 状态与组件细节**：
  - 补齐子组件缺失的 `@Prop` 装饰器，消除父子状态变更未同步问题。
  - 修正 `PeriodsEditor` 节次/开关文案歧义。
  - 加固 4 个 WebView（统一认证/教务/水费等）的页面安全边界与生命周期销毁释放。
- **服务端（`server/`）**：
  - 修复 `poller` 轮询调度、电费解析、假期周次计算与华为 Push JWT 缓存复用问题。
- **手表端（`watch/`）**：
  - 修复单实例 WearEngine 监听冲突与通信超时处理。

---

## 第二部分：审查缺陷与技术债修复进展（全部 13 项已完成 — 2026-12-07）

### 一、高优先项（架构与安全边界）

1. **`entry/src/main/ets/viewmodel/AppStore.ets` `LocalState` 并发写保护与纯逻辑抽离 — 已完成（2026-12-07）**
   - **修复**：引入 `localStateChain` 与 `enqueueLocalState()` 串行写队列，重构 `toggleDone` / `toggleStar` / `toggleMyDay` / `markAllRead`，彻底消除快速连续操作下的 `LocalState` 并发覆盖；同时持续抽离零 Kit 纯逻辑模块（`CookieJar.ets`、`UtilityUsageStats.ets`、`WatchSyncService` 分片协议等）。
   - **可选后续架构项**：若未来大版本需要进一步瘦身，可继续将 `AppStore.ets` 按业务域拆分为独立 Controller / Coordinator（不影响当前稳定性与验收）。

2. **`entry/src/main/ets/service/WebSessionService.ets` 多域名 Cookie 隔离 — 已完成（2026-12-07）**
   - **修复**：新增零 Kit 辅助模块 `entry/src/main/ets/service/CookieJar.ets`（`UT_ORIGIN_COOKIES_V1:` 按 Origin 分桶编码/解码，单域名保持扁平向后兼容）；更新 `WebSessionService.restore` / `capture` / `clear`、`AccountLoginView.clearSourceCookies('water')` 及 `AppStore.cloudPushRegistration()`（水费仅发送 `mapp.zcst.edu.cn` 对应 Cookie，严禁跨域名串域泄露 `sos.zcst.edu.cn` SSO 票据）。
   - **验证**：`tests/security-isolation.test.cjs`。

3. **`StorageMigration.ets` / `AppDatabase.ets` / `BackupService.ets` 恢复一致性与版本校验 — 已完成（2026-12-07）**
   - **修复**：在 `AppDatabase.ets` 接入 `RESTORE_EPOCH` 与 `putIfCurrent()`（`writeText` / `removeText` 校验纪元，`restoreBackupData` 事务内原子递增 `RESTORE_EPOCH` 防止在途旧写覆盖新恢复数据）；在 `BackupService.ets` 新增 `validateManifest()` 并在 `importBackup` 入口强校验 `manifest.json` 的 `schemaVersion === 1`。
   - **验证**：`tests/security-isolation.test.cjs`、`tests/app-database.test.cjs`、`tests/storage.test.cjs`。

4. **`AcademicService.ets` 脚本注入域名校验与 `WaterWebView.ets` 跨页账单合并 — 已完成（2026-12-07）**
   - **修复**：`AcademicService.buildExamScript` / `buildGradeScript` 新增 `expectedOrigin` 参数并在脚本顶部执行 `location.protocol === 'https:' && location.origin === expectedOrigin` 守卫；`AcademicWebView.ets` 传入 `this.store.settings.jwUrl`；`WaterWebView.ets` / `WaterService.ets` 已具备本学期跨页抓取与按学期起点合并去重能力。
   - **验证**：`tests/security-isolation.test.cjs`、`tests/water-service.test.cjs`、`tests/water-bills.test.cjs`。

5. **服务端与云推送协同增强（`server/src/app.cjs` / `store.cjs` / `huawei-push.cjs` / `poller.cjs` / `CloudPushService.ets`） — 已完成（2026-12-07）**
   - **修复**：
     - `server/src/app.cjs`：`createApp` 支持可选 `deviceKeys`（Map / Object）按设备 ID 隔离鉴权，未指定设备回退全局 `apiKey`；
     - `server/src/store.cjs`：AES-256-GCM 升级为 v2 设备 ID AAD 绑定（完全兼容旧版 v1 密文），新增 `mutateDevice` / `flush` 批量落盘及 `tokenInvalidatedAt` 持久化与新 Token 自动复位；
     - `server/src/huawei-push.cjs`：新增 429/5xx 与网络异常有限退避重试，遇到 `80300007` / `80300008` 立即返回 `invalidToken: true` 短路不重试；
     - `server/src/poller.cjs`：单次 `pollDevice` 合并为末尾单次 `flush()`，`pollAll` 引入有限并发池（默认 4），并实现 `tokenInvalidatedAt` 冷却节流；
     - `entry/src/main/ets/service/CloudPushService.ets` & `AppStore.ets`：解析 `/poll` 返回的 `skipped` 与 `pushError` 并清晰反馈至 UI 状态。
   - **验证**：`server/test/*.test.cjs`（58/58 通过）与 `tests/cloud-push.test.cjs`。

---

### 二、中优先项（UI / 性能 / 交互细节）

6. **`entry/src/main/ets/view/SettingsView.ets` 草稿隔离与危险操作二次确认 — 已完成（2026-12-07）**
   - **修复**：`openSection` 切换分组时从已持久化设置重新同步草稿，`saveSettings` 仅在对应分组（`reminders` / `appearance`）校验并提交对应草稿，杜绝跨分组脏字段互相阻塞；退出登录、云推送启用/停用、删除待办与课程均具备确认交互。

7. **`entry/src/main/ets/pages/Index.ets` 更新弹窗、系统栏与遮罩层级 — 已完成（2026-12-07）**
   - **修复**：启动自动 `checkUpdates()` 返回新版本后（结合 `disposed` 生命周期守卫）弹出原生 `AlertDialog` 更新确认框；原生底部导航、安全区适配与沉浸光感遮罩层级已统一。

8. **`TodoListView.ets` 虚拟化列表与 `SidebarView.ets` 计数缓存 — 已完成（2026-12-07）**
   - **修复**：`TodoListView.ets` 使用内联 `List`/`ListItem` 虚拟化渲染并配合 `VisibleListCache.ets` 列表缓存；`SidebarView.ets` 与主界面导航计数已在原生界面重塑中优化。

9. **`ScheduleTextImportView.ets` 异步读取与 `TimetableView.ets` 手势/渲染优化 — 已完成（2026-12-07）**
   - **修复**：`ScheduleTextImportView.ets` 替换同步 `readTextSync` 为异步分块读取 `readSelectedFile` 并增加 `2 MB` 上限校验与 `disposed` 守卫；`TimetableView.ets` 为 `buildCells()` / `buildBlocks()` 增加基于 `revision` / `currentWeek` / `showNonCurrentWeek` / `term` / 节次数的记忆化缓存。

10. **`WatchSyncService.ets` 与 `watch/` 通信与资源规范 — 已完成（2026-12-07）**
    - **修复**：`WatchSyncService.ets` 新增 `trySilentRegister` 并在 `AppStore.initializeInternal` 启动时静默注册 WearEngine 监听；实现 `encodeWatchPackets`（> 960B 自动按 UTF-8 安全分片，<= 960B 保持单包兼容）及 `watch/entry/src/main/js/MainAbility/pages/wear-lite.js` 乱序重组缓冲；`watch/entry/src/main/config.json` 补齐 `window.designWidth: 466`；清理与 `resources/base/` 字节完全一致且未被构建引用的重复目录 `watch/entry/src/main/res/`。
    - **验证**：`tests/watch-protocol.test.cjs`。

---

### 三、低优先与配置/文档项

11. **`entry/obfuscation-rules.txt` 混淆白名单准备 — 已完成（2026-12-07）**
    - **修复**：按模块分类补全全部 JSON 序列化模型、RDB/备份、教务接口、水电、云推送、手表分片协议与桌面卡片字段的 `-keep-property-name` 白名单。

12. **`README.md` 与 `HANDOVER.md` 文档同步 — 已完成（2026-12-07）**
    - **修复**：同步修正技术栈描述（`Live View`、`RDB`、`Asset Store`）、手表资源目录路径（`watch/entry/src/main/resources/`）、`client_id` 配置说明、手表分片与静默监听说明以及最新测试口径（手机端 28 个测试文件、服务端 58 项测试）。

13. **边缘体验细节 — 已完成（2026-12-07）**
    - `CourseTimeline.ets`：`timed()` 支持跨午夜课程与预览时段（`rawEndAt <= startAt` 时自动 `+86400000`），由 `tests/course-live-view.test.cjs` 验证；
    - `TodoWidgetCard.ets`：下拉菜单开启时增加全卡片透明背景层，点击外部区域自动收起（保持零 Kit、零 `FormLink`、零 `getFormRect`）；
    - `AppStore.ets`：`chooseWallpaper` 拷贝或落盘失败时自动删除已创建的孤儿文件；`disableCloudPush` 保留 `cloudPushPending = false` 并将 `saveCloudPushApiKey('')` 异常清晰展示到 `cloudPushStatus`。
