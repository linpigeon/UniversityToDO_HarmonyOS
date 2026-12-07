# 大学事项 HarmonyOS

一款面向大学生的 HarmonyOS 原生事项与课表应用，聚合课程作业、计划、公告、教务课表和系统提醒，并提供桌面小组件。

## 功能

- **事项管理**：我的一天、计划内、作业、公告与已完成事项，支持搜索、优先级以及按课程或来源分组。
- **平台同步**：支持雨课堂、学习通和批改网会话登录及数据同步，登录状态仅保存在本机。
- **教务课表**：支持从正方教务系统或 CSV/TSV 文件导入课表，也可手动编辑课程、学期开始日期和节次时间；重复导入只增改不删除。
- **一屏课表**：完整显示一周课程与十二节课，支持左右滑动切换周次。
- **考试与成绩**：通过教务网页读取分学期考试安排、成绩、专业执行计划、学分、加权绩点和平均分，并保存在本地缓存。
- **宿舍水电费**：支持完美校园学号查询电费、低电量提示，以及统一认证页面读取本学期和往期水费账单。
- **数据备份**：支持 ZIP 跨设备备份与白名单导入，兼容 Windows/Android 的非敏感 JSON；登录会话默认排除并提示重新登录。
- **系统提醒**：课程实况窗提供上课前倒计时、课中计时和下课提醒；可选自有 Docker 服务端定时检查作业、待办、课程与水电，并通过 Push Kit 主动推送新作业、待办截止、逾期摘要、上课与水电提醒。
- **桌面小组件**：分为“今日课程”和“大学事项”两个独立卡片，均支持 2×2、2×4、4×4 三种尺寸；课程卡片显示正在上及今日后续课程，大学事项卡片可在标题处下拉切换我的一天、计划内和公告，条目点击可直达课程编辑或事项详情，并支持手动刷新和深色模式。
- **原生界面**：使用 ArkUI、原生毛玻璃与光感效果，支持浅色、深色和跟随系统主题。

## 技术栈

- HarmonyOS Stage 模型
- ArkTS / ArkUI
- Form Kit 桌面卡片
- Work Scheduler 后台同步
- Notification、Live View 与 Push Kit
- Relational Store（RDB）与 Asset Store 安全存储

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

GT6 轻量工程位于 `watch`，使用同目录或上一级目录的 `signing.local.json` 注入相同签名。单独构建手表 HAP：

```bash
cd watch
DEVECO_SDK_HOME='D:\DevEco Studio\sdk' node "/d/DevEco Studio/tools/hvigor/bin/hvigorw.js" \
  --mode module -p product=default assembleHap --no-daemon --no-incremental
```

手表 HAP 输出到 `watch/entry/build/default/outputs/default/entry-default-signed.hap`。

### 安装到设备

```bash
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

## 使用说明

- 在“设置 → 账号”中登录需要的平台，再回到事项页点击“同步”。
- 在课表页使用导入按钮获取教务课表，使用节次按钮编辑作息，点击课程可修改详情。
- 在“设置 → 提醒”中检查通知、课程实况窗和 Push Kit 状态。
- 后台同步间隔默认为 30 分钟，实际执行时间由系统调度，不保证严格准点。
- 长按桌面应用图标并选择“卡片”，可分别添加“今日课程”或“大学事项”卡片，并选择 2×2、2×4 或 4×4 尺寸。
- 点击课程卡片中的课程可直接打开课表编辑；点击大学事项卡片中的条目可查看事项详情，点击卡片左上角标题可切换我的一天、计划内和公告。

## 数据与隐私

- 待办缓存、课表、设置和平台会话保存在应用本地沙箱。
- 用户可选择在本机加密保存各平台账号密码，仅用于登录和页面填充，不会上传云推送服务端。
- 学习通等平台的超长 Cookie 使用分片方式存储，避免超出系统安全存储单条长度限制。
- 默认不会把 Push Token、平台 Cookie、课表或待办上传到业务服务器。只有用户在“设置 → 提醒”中明确启用云推送后，应用才会把这些数据以及学期、学校 ID、学期开始日期、完成状态和提醒规则上传到用户指定的服务端。账号密码始终不会上传。
- 云推送服务端使用 API 密钥鉴权，并用 AES-256-GCM 加密保存 Cookie、Push Token、课表、待办、完成状态和提醒规则；部署和使用方法见 `server/README.md`。停用时可在客户端删除服务端设备记录。
- 云端提醒（新作业、待办截止、逾期摘要、上课与水电）依赖自有服务端；课程实况窗和桌面卡片仍由本机维护。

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
server/                    Docker 云推送服务端、Compose 配置与测试
watch/                     GT6 独立轻量 JS/FA 工程
  entry/src/main/js/       手表页面、通信与离线快照
  entry/src/main/resources/ 轻量穿戴资源
```

## 发布检查

- 完整执行 Hvigor 构建并确认 `SignHap` 成功。
- 在模拟器或真机验证同步、课表滑动、提醒状态和桌面卡片交互。
- 检查仓库中不包含 `signing.local.json`、签名证书、访问令牌、Cookie、HAP 或构建缓存。

## GT6 手表伴随端

`watch` 是面向华为 GT 系列轻量级智能穿戴的同仓库独立 JS/FA 工程，与手机 Stage 工程使用相同包名。首版提供当前及后续课程、今日待办、完成本地勾选、手动刷新和离线快照；不会同步平台 Cookie、账号密码或 Push Token。

真机联调前需要完成以下一次性配置：

1. 在 AppGallery Connect 为应用申请并启用 Wear Engine 服务，并在 `entry/src/main/module.json5` 的 `metadata` 中配置有效的 `client_id`。
2. 确保手机与 GT6 已在华为运动健康中连接，并同意 Wear Engine 所需授权。
3. 分别获取手机端与手表端签名证书的 SHA256 指纹，转换为不带冒号的 64 位十六进制字符串。
4. 在手机“设置 → 手表”填写手表端证书指纹；在手表“连接”页填写手机端证书指纹，然后保存并同步。
5. 通过 DevEco 构建并安装 `entry` 与 `watch` 两个模块。仅安装手机 HAP 不会自动安装手表端。

手机端启动后会自动静默注册 Wear Engine 监听（无需手动拉起手表应用），单条快照在超过 960 字节时自动按 UTF-8 安全分片传输并在手表端无感重组。手表完成操作与手机端勾选语义一致，只改变本地视图，不修改远端平台作答状态。手机不可用或同步失败时，手表保留并标注上次快照。

## 当前版本

`1.6.2`（`versionCode: 10602`）
