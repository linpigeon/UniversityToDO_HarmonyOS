# 桌面小组件（Form Kit）架构与约束

`UniversityToDo` 提供两类动态桌面卡片，统一由 [university_widget.json](../entry/src/main/resources/base/profile/university_widget.json) 注册，支持 `2×2`、`2×4`、`4×4` 三种规格及系统深浅色自适应：

- **今日课程（`university_course_widget`）**：[`CourseWidgetCard.ets`](../entry/src/main/ets/form/pages/CourseWidgetCard.ets)，展示当前正在上及今日后续课程，点击直达对应课程编辑页。
- **UniversityToDo（`university_todo_widget`）**：[`TodoWidgetCard.ets`](../entry/src/main/ets/form/pages/TodoWidgetCard.ets)，支持标题处切换「我的一天 / 计划内 / 公告」，点击条目直达详情并支持手动刷新。

---

## 1. 真机兼容硬约束（摘自 [AGENTS.md](../AGENTS.md)）

以下规则均由 Mate 80 Pro 真机白卡与 `onAddForm` 超时日志总结而来，修改卡片代码或构建配置时必须严格遵守：

1. **单 FormAbility 架构**：仅允许保留单个 [`UniversityFormAbility.ets`](../entry/src/main/ets/form/UniversityFormAbility.ets) 在一个 Profile 内管理两张卡片，**禁止为两类卡片拆分为多个 `FormExtensionAbility`**（双 FormAbility 曾在真机引发 `onAddForm` 13–25 秒超时被系统 10 秒限制强杀）。
2. **永久禁止 `formProvider.getFormRect`**：严禁在 `onAddForm`、`onFormEvent`、`onUpdateForm`、`onSizeChanged` 或通过 `setTimeout`/`Promise` 间接调用 `getFormRect`；尺寸判断仅使用 `want.parameters[formInfo.FormParam.DIMENSION_KEY]`、`WIDTH_KEY`（`width > 0 && width < 800` 视为 `2×2`）与 `onSizeChanged(newDimension)`。
3. **纯展示模型隔离**：卡片页面只能导入零 Kit 的 [`WidgetModels.ets`](../entry/src/main/ets/form/WidgetModels.ets)，**禁止从卡片页面直接引入** `WidgetData`、`AppDatabase`、AbilityKit、Preferences 或 AssetStore。
4. **`onAddForm` 不得异步调度**：不在 `onAddForm` 中异步调用 `updateForm` 或发起耗时查询；同步本地读取仅允许在单 Ability 路径进行，异常必须返回空态兜底。
5. **交互与列表兼容约束**：
   - 动态卡片交互一律使用 `postCardAction`，**禁止使用 `FormLink`**；
   - 卡片 `List` 的 `ListItem` 必须在 `List`/`ForEach` 中直接内联编写，不使用返回 `ListItem` 的自定义 `@Builder`，也不要用 `Scroll` 代替 `List`。

---

## 2. 热更新导致白屏的根因与构建规避

- **已确认根因**：使用 DevEco daemon 热更新（`-p hotReload=true`）时，`PackageHap` 会依赖 `HotReloadArkTS` 而非 `CompileArkTS`，导致构建目录只输出 `modules.abc` 而缺少 `ets/widgets.abc` 与 `widget/` 目录。真机 FRS 加载缺少 `ets/widgets.abc` 的 HAP 时会报 `GetEntry failed for ets/widgets.abc` 与 `can't find this page`，表现为任何卡片全部白屏。
- **正确恢复方法**：永远不要交付或向真机安装热更新构建的包；执行普通非热更新 `assembleHap`（走 `CompileArkTS`，状态异常时再 clean）即可恢复完整 `ets/widgets.abc`。

---

## 3. 卡片改动后必检命令

每次修改卡片或打包交付前，必须完成以下两项检查：

### 3.1 检查 `getFormRect` 与 `FormLink` 为 0

```powershell
$hits = Select-String -Path (Get-ChildItem -Path "entry\src\main\ets" -Recurse -File).FullName -Pattern "getFormRect|FormLink"
Write-Output "Matches: $($hits.Count)"
```

### 3.2 检查最终签名 HAP 包含 `ets/widgets.abc` 与双卡片页面

**PowerShell**：

```powershell
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead("entry\build\default\outputs\default\entry-default-signed.hap")
try {
  $zip.GetEntry("ets/widgets.abc") | Select-Object FullName, Length
  $sr = New-Object System.IO.StreamReader($zip.GetEntry("ets/widget/component_collection.json").Open())
  $sr.ReadToEnd()
  $sr.Close()
} finally {
  $zip.Dispose()
}
```

**Git Bash**：

```bash
unzip -l entry/build/default/outputs/default/entry-default-signed.hap \
  'ets/widgets.abc' 'ets/widget/component_collection.json'
```

确认输出同时包含 `ets/widgets.abc`（非空）、`CourseWidgetCard.ets` 与 `TodoWidgetCard.ets`，且构建日志中 `SignHap` 成功执行。
