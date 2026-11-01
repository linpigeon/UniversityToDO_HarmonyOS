# 大学事项 HarmonyOS

一款面向大学生的 HarmonyOS 原生事项与课表应用，聚合课程作业、计划、公告、教务课表和系统提醒，并提供桌面小组件。

## 功能

- **事项管理**：我的一天、计划内、作业、公告与已完成事项，支持搜索、优先级以及按课程或来源分组。
- **平台同步**：支持雨课堂、学习通和批改网会话登录及数据同步，登录状态仅保存在本机。
- **教务课表**：支持从正方教务系统导入课表，也可手动编辑课程、学期开始日期和节次时间。
- **一屏课表**：完整显示一周课程与十二节课，支持左右滑动切换周次。
- **系统提醒**：以后台同步和本地系统提醒为主，支持日历备用提醒；Push Kit 可用于后续云端推送。
- **桌面小组件**：4×4 卡片可切换我的一天、计划内和公告，显示接下来两节课程，并支持手动刷新、深色模式及跳转回应用。
- **原生界面**：使用 ArkUI、原生毛玻璃与光感效果，支持浅色、深色和跟随系统主题。

## 技术栈

- HarmonyOS Stage 模型
- ArkTS / ArkUI
- Form Kit 桌面卡片
- Work Scheduler 后台同步
- Notification、Calendar 与 Push Kit
- Preferences 本地持久化

项目未引入第三方运行时依赖。

## 环境要求

- DevEco Studio
- HarmonyOS SDK `26.0.0`
- 支持对应 API 等级的 HarmonyOS 模拟器或真机
- 如需推送和真机签名，需要有效的华为开发者账号及 AGC 配置

## 本地构建

1. 使用 DevEco Studio 打开项目根目录。
2. 等待 Hvigor 和 SDK 初始化完成。
3. 配置签名，然后构建 `entry` 模块。

项目通过根目录的 `signing.local.json` 注入本地签名，该文件已被 Git 忽略，不会上传。文件格式如下，替换为自己的路径和签名信息：

```json
{
  "name": "push",
  "type": "HarmonyOS",
  "material": {
    "storeFile": "D:/HarmonyOSKeys/example/example.p12",
    "storePassword": "你的密钥库密码",
    "keyAlias": "example",
    "keyPassword": "你的密钥密码",
    "signAlg": "SHA256withECDSA",
    "profile": "D:/HarmonyOSKeys/example/example.p7b",
    "certpath": "D:/HarmonyOSKeys/example/example.cer"
  }
}
```

也可以在 DevEco Studio 的签名配置界面中自动签名。请勿提交真实证书、密码、Cookie 或访问令牌。

### 命令行构建

在 Git Bash 中按本机 DevEco Studio 安装路径执行：

```bash
DEVECO_SDK_HOME='D:\DevEco Studio\sdk' node "/d/DevEco Studio/tools/hvigor/bin/hvigorw.js" \
  --mode module -p product=default assembleHap --no-daemon --no-incremental
```

签名 HAP 输出到：

```text
entry/build/default/outputs/default/entry-default-signed.hap
```

### 安装到设备

```bash
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

## 使用说明

- 在“设置 → 账号”中登录需要的平台，再回到事项页点击“同步”。
- 在课表页使用导入按钮获取教务课表，使用节次按钮编辑作息，点击课程可修改详情。
- 在“设置 → 提醒”中检查系统通知、日历备用提醒和 Push Kit 状态。
- 后台同步间隔默认为 30 分钟，实际执行时间由系统调度，不保证严格准点。
- 长按桌面应用图标，选择“卡片”，将“大学事项”4×4 卡片添加到桌面。

## 数据与隐私

- 待办缓存、课表、设置和平台会话保存在应用本地沙箱。
- 应用不保存平台账号密码。
- 学习通等平台的超长 Cookie 使用分片方式存储，避免超出系统安全存储单条长度限制。
- 当前版本不会把 Push Token 上传到业务服务器。
- 本地提醒不依赖自有服务器；云端 Push Kit 主动推送仍需服务端及相应凭证。

## 项目结构

```text
AppScope/                    应用级配置与资源
entry/src/main/ets/
  background/               后台同步 Extension
  common/                   通用工具
  data/                     本地数据库与持久化
  entryability/             应用入口
  form/                     桌面卡片与数据装配
  model/                    设置、课程和事项模型
  pages/                    主页面
  service/                  同步、课表、提醒和推送服务
  view/                     ArkUI 页面组件
  viewmodel/                应用状态与业务编排
entry/src/main/resources/   界面资源与卡片配置
Simulation/                 模拟器配置
```

## 发布检查

- 完整执行 Hvigor 构建并确认 `SignHap` 成功。
- 在模拟器或真机验证同步、课表滑动、提醒状态和桌面卡片交互。
- 检查仓库中不包含 `signing.local.json`、签名证书、访问令牌、Cookie、HAP 或构建缓存。

## 当前版本

`1.0.0`（`versionCode: 1000000`）
