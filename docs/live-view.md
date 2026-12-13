# 课程实况窗（SCHEDULE）接入与调试指南

`UniversityToDo` 的课程实况窗基于 HarmonyOS **Live View Kit** 实现，使用华为官方 **`SCHEDULE`（日程/课程提醒）** 场景，并严格遵循华为《实况窗设计规范》与 SDK 26 接口约束（单条实况窗生命周期不超过 8 小时，2 小时未更新自动隐藏胶囊，4 小时未更新自动清除）。

核心实现位于：
- [CourseTimeline.ets](../entry/src/main/ets/service/CourseTimeline.ets)：时间线相位计算、视觉字符宽截断与模板文案装配
- [CourseLiveViewService.ets](../entry/src/main/ets/service/CourseLiveViewService.ets)：Live View Kit 状态机、`isMute` 静默防骚扰、模板构建与异常处理

---

## 1. 三态模板与字段规范

| 阶段 (`phase`) | 触发时间窗口 | 卡片扩展区模板 (`layoutType`) | 胶囊形态 (`capsule`) | 计时器与正文 | `isMute` 策略 | 结束保留 (`keepTime`) |
| --- | --- | --- | --- | --- | --- | --- |
| 课前 `upcoming` | 距上课 ≤ 30 分钟（课间 ≤ 15 分钟优先切下一节） | `LAYOUT_TYPE_FLIGHT`（左右文本：开始/预计下课时间 + 精简地点 ≤ 6 中文 + 可选底部 `授课教师：xxx`） | `CAPSULE_TYPE_TIMER`（倒计时，`status: 1`） | 附带 `LiveView.timer` 倒计时；正文嵌入 `${placeholder.timer}` | `true`（静默） | `0` |
| 课中 `current` | 上课中 `[startAt, endAt)` | `LAYOUT_TYPE_PROGRESS`（实线进度条 + 叠置指示点 `course_indicator.png` + 起止图标） | `CAPSULE_TYPE_TIMER`（正计时，`status: 1`） | 附带 `LiveView.timer` 正计时；正文嵌入 `${placeholder.timer}` | **仅首次进入真实课中为 `false`**，后续定时刷新与预览均为 `true` | `0` |
| 下课 `after` | 下课后 ≤ 5 分钟 | `LAYOUT_TYPE_PROGRESS`（100% 完成态，无指示点） | `CAPSULE_TYPE_TEXT`（`已下课`，`status: -1`） | 不附带 `timer`；静态结束摘要 | `true`（静默） | `300` 秒（5 分钟） |
| 主动终止 / 无课 `stopped` | 点击“立即结束预览”或关闭开关 | `LAYOUT_TYPE_PROGRESS`（100% 完成态，无指示点） | `CAPSULE_TYPE_TEXT`（`已结束`，`status: -1`） | 不附带 `timer`；调用 `forceStop()` | `true`（静默） | `0`（立即消失） |

### 规范要点

- **文本长度限制**：状态栏胶囊副文本通过 `compactText(name, 6)` 严格控制在 6 个中文视觉单位内；卡片固定区正文不使用分段 `textColor`，由系统自动适配深浅色模式。
- **点击跳转**：`primary.clickAction` 使用 `WantAgent` 携带 `{ target: 'timetable' }` 拉起 `EntryAbility` 并直达课表页。
- **跨午夜支持**：`CourseTimeline` 支持如 `23:22–00:12` 等跨午夜课程时间计算。

---

## 2. 专用透明底图标清单

所有实况窗图标均存放于 `entry/src/main/resources/rawfile/`，均为抗锯齿 8-bit RGBA 透明底 PNG（体积均 < 2 KB，远低于 30 KB 限制）：

| 文件名 | 尺寸 | 视觉规范与用途 |
| --- | --- | --- |
| `course_capsule.png` | `96×96` | 预留约 22% 安全边距，纯白扁平极简书本图案，适配系统状态栏/锁屏胶囊同心圆裁切 |
| `course_start.png` | `64×64` | 品牌蓝圆形底（`#317AF7`）+ 纯白圆角播放三角形，进度条起点图标 |
| `course_end.png` | `64×64` | 青绿色圆形底（`#17A37A`）+ 纯白圆角对勾 `✓`，进度条终点图标 |
| `course_indicator.png` | `64×64` | 纯白圆盘 + `#317AF7` 圆环边框及中心小圆点，课中实时进度指示点 |

---

## 3. AGC 权限、Profile 与白名单联调流程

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

## 4. 应用内调试与常见错误码

### 应用内预览入口

在手机端进入 **「设置 → 提醒、实况窗与云推送」**：
- **预览课前样式**：触发 15 分钟后开课的示例课程（含授课教师与 `LAYOUT_TYPE_FLIGHT` 左右文本模板）；
- **预览课中样式**：触发已上课 12 分钟的示例课程（含实线进度条与正计时胶囊）；
- **立即结束预览**：调用 `forceStop()` 以 `keepTime: 0` 立即清除预览实况窗。

### 常见错误码速查

| 错误码 | 含义 | 排查方向 |
| --- | --- | --- |
| `1003500004` | 系统未开启该应用的实况窗开关 | 检查系统「设置 → 通知与状态栏 / 应用管理」中 `UniversityToDo` 的实况窗开关 |
| `1003500005` | 实况窗权益未生效或 Profile 未包含权益 | 核对 AGC `SCHEDULE` 权限状态、重新签发 `.p7b` Profile 重新签包，并确认调试设备 Push Token 已加入白名单且满 24 小时 |
| `1003500006` | 相同 `id` 的实况窗已存在 | `CourseLiveViewService` 已自动捕获并回退调用 `updateLiveView` |
| `1003500009` / `1003500010` | 实况窗不存在或已结束 | `CourseLiveViewService` 更新时自动降级重建 `startLiveView`，停止时静默忽略 |
