# 项目协作与小组件约束

## 真机白卡根因（当前结论）

- Mate 80 Pro 真机日志显示：双 FormAbility（Course/Todo）在 onAddForm 阶段约 13–25 秒超时，被系统按 10 秒限制终止。
- 初期曾据此怀疑 `formProvider.getFormRect`，并因此永久禁止该调用；移除后仍然复发，说明它不是唯一根因，且不得恢复。
- 后续验证：纯文本页面、无数据读取、`extensionProcessMode=instance` 仍出现空白并超时；`List`/`ListItem` 与卡片 UI 不是该超时的根因。
- 已确认的直接加载根因（构建产物层面）：HAP 缺少 `ets/widgets.abc` 时，真机 FRS 会报 `GetEntry failed for ets/widgets.abc` 与 `can't find this page ...`，任何纯文本或业务 UI 都会白屏。
- 已复现的触发链：DevEco daemon 热更新（`hotReload=true`）→ `PackageHap` 依赖 `HotReloadArkTS`（而非 `CompileArkTS`）→ `loader_out/default/ets` 只生成 `modules.abc`，不生成 `widgets.abc` 与 `widget/` 目录 → `PackageHap` 直接打包该目录 → HAP 缺少页面产物。CLI 有效复现参数为 `-p hotReload=true` 且 daemon；`hotReloadBuild=true` 不是触发键。
- 普通 `assembleHap` 使用 `CompileArkTS`，会生成 `ets/widgets.abc`；普通构建本身不会移除它。普通 CompileArkTS 构建可恢复 `widgets.abc`，状态异常时再执行 clean，不应把 clean 夸大为每次唯一方法。
- 当前真机兼容结论：Mate 80 Pro 采用**单个 UniversityFormAbility + 一个 profile 内多个 form 页面**（课程/待办）的架构；该单 Ability 路径是历史上真机验证可用的路径。禁止为两类卡片注册多个 FormExtensionAbility。
- 禁止在 FormExtensionAbility 的 `onAddForm`/`onFormEvent`/`onUpdateForm`/`onSizeChanged` 及其他生命周期中调用 `formProvider.getFormRect`，也不得通过 setTimeout/Promise 间接调用。

## 小组件实现约束

- 尺寸取 `want.parameters[formInfo.FormParam.DIMENSION_KEY]` 与 `onSizeChanged(newDimension)`；允许在 `onAddForm` 使用 Want 自带的 `WIDTH_KEY` 识别窄卡（width > 0 且 < 800 视为 2×2）；`newRect` 不参与尺寸计算，不使用像素阈值修正。仍禁止 `getFormRect` 及任何异步尺寸查询。
- `onAddForm` 不得调度 `updateForm` 或异步查询；同步本地读取仅允许在已验证的单 Ability 路径，异常必须返回空态。
- 卡片 UI 只能导入零 Kit 的纯展示模型（`WidgetModels.ets`），禁止从卡片页面引入 `WidgetData`、`AppDatabase`、AbilityKit、Preferences、AssetStore。
- 动态卡片交互一律使用 `postCardAction`，不使用 `FormLink`。
- 真机兼容规避规则：Form `List` 的 `ListItem` 应在 `List`/`ForEach` 中直接内联，不使用自定义 `@Builder` 返回 `ListItem`；不要用 `Scroll` 代替 `List`。此前空卡问题已确认并非由 List 引起，本条仅作为结构兼容约束保留。

## 协作与验收

- 本项目代码修改与构建由 DeepSeek 子代理执行；真机与模拟器 UI 交互测试由用户本人执行，子代理不要用 HDC 做 UI 测试。
- 每次卡片改动后必须检查最终 HAP 包含 `ets/widgets.abc` 与两个 form 页面，并确认 SignHap 成功；执行 DevEco 热更新后不得直接交付或安装该包，必须先执行普通 `assembleHap`（必要时 clean）恢复完整产物。同时在 `entry/src/main/ets` 全仓搜索 `getFormRect`，结果必须为 0，再交给用户进行 UI 验收。
