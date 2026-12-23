# 课程实况窗（SCHEDULE）接入与调试指南

`UniversityToDo` 的课程实况窗基于 HarmonyOS **Live View Kit** 与华为 **Push Kit (`push-type: 7`)** 双通道协同实现，使用华为官方 **`SCHEDULE`（日程/课程提醒）** 场景，并严格遵循华为《实况窗设计规范》与 SDK 26 接口约束（单条实况窗生命周期不超过 8 小时，2 小时未更新自动隐藏胶囊，4 小时未更新自动清除）。

核心实现位于：
- [CourseTimeline.ets](../entry/src/main/ets/service/CourseTimeline.ets)：时间线相位计算、视觉字符宽截断、精确边界调度器 `nextLiveViewTransitionDelayMs` 与三态文案装配
- [CourseLiveViewService.ets](../entry/src/main/ets/service/CourseLiveViewService.ets)：Live View Kit 状态机、`getActiveLiveView` 状态恢复与 `1003500011` 自愈、防频控指纹去重、`isMute` 静默防骚扰、模板与折叠屏外屏构建
- [AppLifecycle.ets](../entry/src/main/ets/service/AppLifecycle.ets) & [EntryAbility.ets](../entry/src/main/ets/entryability/EntryAbility.ets)：前台恢复监听，切回前台 0ms 即刻刷新实况窗
- [reminders.cjs](../server/src/reminders.cjs) / [huawei-push.cjs](../server/src/huawei-push.cjs) / [poller.cjs](../server/src/poller.cjs)：服务端 Push Kit V3 `push-type: 7` 云端实况窗兜底推送

---

## 1. 三态模板与视觉规范

| 阶段 (`phase`) | 触发时间窗口 | 固定区与右上角辅助区 (`extensionData`) | 扩展区模板 (`layoutType`) | 胶囊形态 (`capsule`) | 配色与外屏 (`external`) | `isMute` 策略 | 结束保留 (`keepTime`) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 课前 `upcoming` | 距上课 ≤ `max(30, classReminderMinutes)` 分钟（课间 ≤ 15 分钟优先切下一节） | 纯净课程名；正文「距上课 `${placeholder.timer}` · 地点」高亮倒计时；右上角胶囊 `即将上课` | `LAYOUT_TYPE_FLIGHT`（左右时间 + 居中时长 `100分钟` + 底部合并 `教师 · 教室`） | `CAPSULE_TYPE_TIMER`（倒计时，`status: 1`，课程名 ≤ 4 字） | 鸿蒙蓝 `#FF0A59F7`；外屏 `#F1F5FF` | `true`（静默） | `0` |
| 课中 `current` | 上课中 `[startAt, endAt)` | 纯净课程名；正文「距下课 `${placeholder.timer}` · 地点」高亮倒计时；右上角胶囊 `08:00-09:40` | `LAYOUT_TYPE_PROGRESS`（仅展示粗实线 `LINE_TYPE_THICK_SOLID_LINE` 纯进度条，不展示指示圆点与节点圆圈） | `CAPSULE_TYPE_TIMER`（**距下课倒计时**，`status: 1`，课程名 ≤ 4 字） | 翡翠绿 `#FF0B8A5E` / 轨道 `#240B8A5E`；外屏 `#EEF8F4` | **仅首次进入真实课中为 `false`**，后续定时刷新与预览均为 `true` | `0` |
| 下课 `after` | 下课后 ≤ 5 分钟 | `已下课 · 课程名`；若有下节课则高亮 `下节 HH:mm` 及课程/地点，右上角 `下节 HH:mm`；否则 `今日课程已结束` + `已下课` | `LAYOUT_TYPE_PROGRESS`（100% 粗实线纯进度条完成态，不展示指示圆点与节点圆圈） | `CAPSULE_TYPE_TEXT`（`已下课`，`status: -1`） | 翡翠绿 `#FF0B8A5E`；外屏 `#EEF8F4` | `true`（静默） | `300` 秒（5 分钟） |
| 主动终止 / 无课 `stopped` | 点击“立即结束预览”或关闭开关 | `课程已结束` / `今日课程状态已更新` / `已结束` | `LAYOUT_TYPE_PROGRESS`（100% 粗实线纯进度条完成态，不展示指示圆点与节点圆圈） | `CAPSULE_TYPE_TEXT`（`已结束`，`status: -1`） | 翡翠绿 `#FF0B8A5E`；外屏 `#EEF8F4` | `true`（静默） | `0`（立即消失） |

### 规范要点

- **富文本高亮一致性**：`PrimaryData.content` 仅对倒计时 / 下节课时间段设置单一 `textColor`（`#FF0A59F7` 或 `#FF0B8A5E`），其余文本不设 `textColor`，由系统自动适配深浅色模式。
- **胶囊与辅助区**：状态栏胶囊副文本通过 `compactText(name, 4)` 控制在 4 个中文视觉单位内并显式设置 `isContentDisplayed: true`，避免与倒计时挤压截断；卡片右上角使用 `EXTENSION_TYPE_CAPSULE_TEXT` 展示阶段或时段标签。
- **点击跳转**：`primary.clickAction` 与 `extensionData.clickAction` 均使用 `WantAgent` 携带 `{ target: 'timetable' }` 拉起 `EntryAbility` 并直达课表页。
- **进度条极简样式**：课中 `current` 与结束态 `after`/`stopped` 的 `LAYOUT_TYPE_PROGRESS` 仅展示粗实线进度条（`LINE_TYPE_THICK_SOLID_LINE`、`indicatorType: INDICATOR_TYPE_UNDISPLAYED`），不传递 `indicatorIcon`；由于 HarmonyOS 真机运行时对 `LAYOUT_TYPE_PROGRESS` 强制校验 `nodeIcons` 为必填（长度 2–5 的有效 PNG 数组，缺失将报 `401`），代码传入 `['course_node_empty.png', 'course_node_empty.png']`（100% 全透明占位图），以实现无圆圈纯进度条效果。
- **跨午夜支持**：`CourseTimeline` 支持如 `23:22–00:12` 等跨午夜课程时间计算。

---

## 2. 专用透明底图标清单

所有实况窗图标均存放于 `entry/src/main/resources/rawfile/`，均为抗锯齿 8-bit RGBA 透明底 PNG（体积均 < 2 KB，远低于 30 KB 限制）：

| 文件名 | 尺寸 | 视觉规范与用途 |
| --- | --- | --- |
| `course_capsule.png` | `96×96` | 预留 22% 安全边距，纯白 `#FFFFFF` 扁平圆角双页展开书本/课表图标，适配系统状态栏/锁屏胶囊同心圆裁切 |
| `course_node_empty.png` | `16×16` | 100% 全透明 8-bit RGBA PNG，用于满足真机 `LAYOUT_TYPE_PROGRESS` 对 `nodeIcons` 的必填校验，实现无圆圈纯进度条展示 |
| `course_start.png` | `48×48` | 历史保留素材（当前已替换为 `course_node_empty.png`，不在载荷中下发） |
| `course_end.png` | `48×48` | 历史保留素材（当前已替换为 `course_node_empty.png`，不在载荷中下发） |
| `course_indicator.png` | `56×56` | 历史保留素材（当前进度条已移除指示圆点，不在载荷中下发） |

---

## 3. 推送及时性与双端协同机制

1. **精确边界调度器（客户端前后台）**：`AppStore.scheduleNextLiveViewTick()` 调用 `nextLiveViewTransitionDelayMs(...)` 精确预约下一次跳变（`startAt - upcomingWindowMs`、`startAt`、`endAt`、`endAt + 5min` 以及课中每 2 分钟进度推进、预览到期自动恢复），消除 60 秒轮询漂移。
2. **前台即刻刷新**：`EntryAbility.onForeground()` 通过 `AppLifecycle` 通知 `AppStore.onAppForeground()`，切回前台或亮屏解锁时 0ms 立即同步实况窗并拉取云端离线通知。
3. **后台兜底调度**：开启课程实况窗但平台自动刷新设为 `0` 时，`BackgroundSyncService` 自动以最小 20 分钟周期注册 `WorkSchedulerExtensionAbility` 兜底刷新。
4. **状态恢复与防频控**：`CourseLiveViewService` 首次同步通过 `getActiveLiveView(20261125)` 恢复活跃态与 `sequence`，遇到 `1003500011` 自动抬高版本号重试一次；通过轻量进度指纹去重避免触发 `1003500008` 频控。
5. **云端 Push Kit `push-type: 7` 联动**：客户端注册设备时透传 `reminders.courseLiveViewEnabled`，服务端 `Poller` 在轮询周期内按阶段变化与 10% 进度档位去重推送 `push-type: 7` 云端实况窗更新，在端侧彻底被系统冻结时仍可从云端拉起或更新卡片。

---

## 4. AGC 权限、Profile 与白名单联调流程

真机必须同时满足 **场景权益 + 含权益 Profile + 声明能力 +（未上架正式发布时的）白名单设备** 才能开启实况窗开关并正常弹出：

1. **开通 AGC 实况窗权限**：在 AppGallery Connect 为应用申请 Live View Kit 权限，场景选择 **`SCHEDULE`**（课程提醒）。
2. **确认能力声明**：根目录 [build-profile.json5](../build-profile.json5) 的 `app.capabilities[0].config` 已包含：
   ```json
   {
     "name": "Live View Kit",
     "capability": "com.huawei.service.liveView.entry"
   }
   ```
3. **重签 Debug / Release Profile**：在 AGC「证书、APP ID 和 Profile → Profile」重新生成 Debug 与 Release `.p7b`，确保 Profile 内包含 `com.huawei.service.liveView.entry`，并更新本地 `signing.local.json` / `signing.release.local.json`。
4. **添加白名单调试设备（未正式上架前必做）**：
   - 路径：AGC「我的项目 → 增长 → 推送服务 → 配置 → 实况窗-白名单设备管理」；
   - 填入目标真机上的应用 **Push Token**（注意：**不是设备 UDID**，可在应用内「设置 → 提醒、实况窗与云推送」获取）；
   - 按华为官方说明，**白名单添加后需满 24 小时方可在真机生效**。
5. **模拟器与真机差异**：
   - **模拟器**：通常不做云端实况窗权益与白名单校验，可立即预览 `SCHEDULE` 卡片与胶囊布局效果；
   - **真机**：强校验 Profile 权益、系统实况窗总开关及白名单（或正式发布权益）。

---

## 5. 应用内调试与常见错误码

### 应用内预览入口

在手机端进入 **「设置 → 提醒、实况窗与云推送」**：
- **预览课前样式**：触发 15 分钟后开课的示例课程（含授课教师/教室与 `LAYOUT_TYPE_FLIGHT` 左右文本模板）；
- **预览课中样式**：触发已上课 12 分钟的示例课程（含粗实线进度条与距下课倒计时胶囊）；
- **立即结束预览**：调用 `forceStop()` 以 `keepTime: 0` 立即清除预览实况窗。

### 常见错误码速查

| 错误码 | 含义 | 排查方向 |
| --- | --- | --- |
| `1003500004` | 系统未开启该应用的实况窗开关 | 检查系统「设置 → 通知与状态栏 / 应用管理」中 `UniversityToDo` 的实况窗开关 |
| `1003500005` | 实况窗权益未生效或 Profile 未包含权益 | 核对 AGC `SCHEDULE` 权限状态、重新签发 `.p7b` Profile 重新签包，并确认调试设备 Push Token 已加入白名单且满 24 小时 |
| `1003500006` | 相同 `id` 的实况窗已存在 | `CourseLiveViewService` 已自动捕获并回退调用 `updateLiveView` |
| `1003500008` | 单秒/频次超出实况窗更新限制 | `CourseLiveViewService` 已通过进度指纹去重避免高频重复下发 |
| `1003500009` / `1003500010` | 实况窗不存在或已结束 | `CourseLiveViewService` 更新时自动降级重建 `startLiveView`，停止时静默忽略 |
| `1003500011` | `sequence` 版本号落后于系统活跃实例 | `CourseLiveViewService` 已自动调用 `getActiveLiveView` 抬升 `sequence` 并重试 |
