# 开发、构建与测试指南

本文档面向参与 `UniversityToDo`（`com.CompanyName.UniversityTodos`）开发、调试与发布验证的工程师，涵盖本地环境、签名配置、命令行构建、自动化测试与发布自查清单。

---

## 1. 环境要求

- **IDE**：DevEco Studio（内置 Node.js 与 Hvigor 工具链）
- **SDK**：HarmonyOS SDK `26.0.0`（`compatibleSdkVersion: 26.0.0` / `targetSdkVersion: 26.0.0`）
- **Node.js**：Node.js 22（用于运行自动化单测与 `server/` 云推送服务端）
- **测试环境**：HarmonyOS 真机或模拟器（如需 Push Kit、Live View Kit、Wear Engine 真机调试，需要对应 AGC 开发者账号及应用权益）

---

## 2. 本地签名配置

项目通过根目录 [hvigorfile.ts](../hvigorfile.ts) 读取本地签名文件（已加入 [`.gitignore`](../.gitignore)，严禁提交至 Git）：

- **Debug 签名**：`signing.local.json`
- **Release 签名**：`signing.release.local.json`

`signing.local.json` 结构示例（请替换为本机路径与口令占位符）：

```json
{
  "name": "push",
  "type": "HarmonyOS",
  "material": {
    "storeFile": "D:/HarmonyOSKeys/example/example.p12",
    "storePassword": "<your-store-password>",
    "keyAlias": "example",
    "keyPassword": "<your-key-password>",
    "signAlg": "SHA256withECDSA",
    "profile": "D:/HarmonyOSKeys/example/exampleDebug.p7b",
    "certpath": "D:/HarmonyOSKeys/example/example.cer"
  }
}
```

### 注入机制说明

- [hvigorfile.ts](../hvigorfile.ts) 在构建时会读取根目录 `signing.local.json` 并注入 `signingConfig`；
- 若设置了环境变量 `HARMONYOS_PROFILE`，会临时覆盖 `material.profile`（便于在不改动配置文件的情况下切换调试 Profile）；
- 手表端 [watch/hvigorfile.ts](../watch/hvigorfile.ts) 优先读取 `watch/signing.local.json`，不存在时回退读取上级目录 `../signing.local.json`。
- `.gitignore` 已忽略 `signing.local.json`、`signing.release.local.json`、`*.p12`、`*.p7b`、`*.cer`、`*.csr`、`*.hap`、`server/.env`、`server/service-account.json` 与 `agconnect-services.json`。

---

## 3. 命令行构建

> **重要提醒**：严禁使用 DevEco daemon 热更新（`-p hotReload=true`）产物交付或测试桌面卡片。热更新会走 `HotReloadArkTS` 而不生成 `ets/widgets.abc` 与 `widget/` 产物，导致真机桌面卡片白屏。交付与验收前必须执行普通非热更新 `assembleHap`。

### 3.1 手机端（`entry` 模块）

**PowerShell（推荐）**：

```powershell
$env:DEVECO_STUDIO_HOME = 'D:\DevEco Studio'
$env:DEVECO_SDK_HOME = 'D:\DevEco Studio\sdk'
$env:NODE_HOME = 'D:\DevEco Studio\tools\node'
$env:Path = "D:\DevEco Studio\tools\node;$env:Path"
& "D:\DevEco Studio\tools\hvigor\bin\hvigorw.bat" assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
```

**Git Bash**：

```bash
DEVECO_SDK_HOME='D:\DevEco Studio\sdk' node "/d/DevEco Studio/tools/hvigor/bin/hvigorw.js" \
  --mode module -p product=default -p buildMode=debug assembleHap --no-daemon
```

签名包输出路径：

```text
entry/build/default/outputs/default/entry-default-signed.hap
```

> 若仅修改了 `.p7b` Profile 等外部签名材料，建议先删除旧的 `entry/build/default/outputs/default/entry-default-signed.hap` 再执行 `assembleHap`，确保 `SignHap` 任务实际重新签发而非 `UP-TO-DATE`。

### 3.2 GT6 手表端（`watch` 模块）

在 `watch/` 目录单独构建轻量 JS/FA 手表包：

```powershell
Set-Location watch
$env:DEVECO_SDK_HOME = 'D:\DevEco Studio\sdk'
& "D:\DevEco Studio\tools\hvigor\bin\hvigorw.bat" assembleHap --mode module -p product=default --no-daemon
```

或 Git Bash：

```bash
cd watch
DEVECO_SDK_HOME='D:\DevEco Studio\sdk' node "/d/DevEco Studio/tools/hvigor/bin/hvigorw.js" \
  --mode module -p product=default assembleHap --no-daemon
```

输出路径：`watch/entry/build/default/outputs/default/entry-default-signed.hap`。

### 3.3 设备安装与重启

使用占位符 `<device-id>` 替换为 `hdc list targets` 返回的设备标识：

```powershell
$HDC = "D:\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"
& $HDC list targets
& $HDC -t <device-id> install -r entry\build\default\outputs\default\entry-default-signed.hap
```

若覆盖安装后应用未自动重启或界面未刷新，可执行强停重拉（真机锁屏时 `aa start` 可能报错，需先解锁屏幕）：

```powershell
& $HDC -t <device-id> shell aa force-stop com.CompanyName.UniversityTodos
& $HDC -t <device-id> shell aa start -b com.CompanyName.UniversityTodos -a EntryAbility
```

---

## 4. 自动化测试

### 4.1 手机端与公共逻辑单测（30 个测试文件）

```powershell
$env:DEVECO_STUDIO_HOME = 'D:\DevEco Studio'
node tools/run-tests.cjs
```

测试套件涵盖课表解析、数据模型与 RDB 迁移、五平台登录/同步逻辑、备份事务、手表分片协议、**682 组 WCAG 2.1 对比度合规校验**、**跨端事项云同步协议与冲突保护测试**（`tests/cloud-sync.test.cjs`），以及**课程实况窗时间线与生命周期测试**（`tests/course-live-view.test.cjs`）。

### 4.2 云推送服务端单测（58 项测试）

```powershell
node --test server/test/*.test.cjs
```

测试涵盖设备注册与契约校验、AES-256-GCM（AAD 绑定设备 ID）落盘恢复、作业/水电独立基线、有限并发轮询池、Push Kit V3 重试与无效 Token 冷却、中国时区提醒调度以及 Cookie 过期去重。

---

## 5. 发布前自查清单

1. **普通构建与签名成功**：执行非热更新 `assembleHap`，日志包含 `CompileArkTS`、`PackageHap` 与 `SignHap` 且 `BUILD SUCCESSFUL`。
2. **卡片产物与约束合规**：确认 `entry-default-signed.hap` 内包含 `ets/widgets.abc` 与双卡片页面，且 `entry/src/main/ets` 全目录检索 `getFormRect` 与 `FormLink` 均为 `0`（详见 [桌面小组件架构与约束](widgets.md)）。
3. **测试全绿**：手机端 30 个测试文件与服务端 58 项测试全部通过。
4. **应用版本核对**：运行 `node tools/check-version.mjs` 确认版本信息一致（`1.7` / `1007000`）。
5. **隐私与仓库卫生**：确认 `git status` 中未混入 `signing.local.json`、`signing.release.local.json`、`*.p7b`、`*.p12`、`*.cer`、`server/.env`、`server/service-account.json`、`agconnect-services.json` 或 `*.hap`。
