# UniversityToDo（HarmonyOS）项目交接文档

> 整理日期：2026-12-19  
> 当前应用版本：`1.7`（`versionCode: 1007000`）  
> 应用包名：`com.CompanyName.UniversityTodos`  
> 当前主分支：`main`（已与主仓 `2026-12-19` 基线完成对齐：统一云服务端 `cloud-server` 云账号/审批/头像/离线收件箱/SSE/推送 v3、「已完成」统一语义与全站跨页搜索、珠海科技学院信息门户与教务/门户双保活、紧凑型日期时间选择器与 5 步交互式新手向导）

---

## 1. 接手必读

本项目包含 HarmonyOS 手机端（Stage / ArkTS）、GT6 手表轻量伴随端（`watch/`）以及可选自托管云推送服务端（`server/`）。所有环境搭建、命令行构建、架构细节、实况窗接入、卡片约束与手表配置已拆分至 `docs/`，阅读本交接文档时请配合以下索引使用：

- [开发与构建指南](docs/development.md)（签名注入、非热更新 `assembleHap`、测试命令）
- [系统架构与模块说明](docs/architecture.md)（三端架构、目录树、RDB 与五平台边界）
- [课程实况窗（SCHEDULE）接入与调试指南](docs/live-view.md)（实况窗模板、图标、AGC 权益与白名单流程）
- [桌面小组件架构与约束](docs/widgets.md) & [AI 协作与卡片硬约束](AGENTS.md)
- [GT6 手表伴随端配置指南](docs/watch.md) & [云推送服务端部署与 API 说明](server/README.md)

### 核心协作注意事项

1. **桌面卡片红线**：严格维持单 `UniversityFormAbility` + 双卡片页面结构；严禁恢复 `formProvider.getFormRect` 或 `FormLink`；交付前务必用普通非热更新 `assembleHap` 构建并核验包内存在 `ets/widgets.abc`（详见 [docs/widgets.md](docs/widgets.md)）。
2. **禁止在仓库中残留或提交任何密钥材料**：`signing.local.json`、`signing.release.local.json`、`*.p7b`、`*.p12`、`*.cer`、`server/.env`、`server/service-account.json`、`agconnect-services.json`、Cookie、Push Token 与公网服务配置不得入库或写入日志/文档。
3. **不要恢复已废弃实现**：早期后台代理提醒与系统日历提醒已移除，请勿从历史分支恢复。

---

## 2. 当前验证状态汇总（截至 2026-12-19）

| 项目 | 当前状态 | 说明 |
| --- | --- | --- |
| 手机端自动测试 | **通过（35 / 35）** | `node tools/run-tests.cjs`（含 682 组 WCAG 2.1 对比度、实况窗、云账号/推送 v3/云同步、统一已完成与全站搜索、信息门户与双保活、紧凑日期时间选择器与 5 步向导测试） |
| 服务端自动测试 | **通过（58 / 58）** | `node --test server/test/*.test.cjs` |
| 主仓 `2026-12-19` P0 对齐 | **代码与单测通过，待真机端到端回归** | 已完成统一云服务端 `cloud-server`（云账号注册审批/配对/设备治理/自定义头像/离线收件箱/SSE `push_token_invalid` 与 Push v3 策略）及「已完成」统一语义对齐 |
| 主仓 `2026-12-19` P1 对齐 | **代码与单测通过，待真机 UI 验收** | 已完成全站跨页搜索与自动返回原页、珠海科技学院信息门户与教务/门户 10 分钟静默双保活、待办编辑器紧凑日期时间选择器与 5 步可重看新手向导（含一键直达与合规保留） |
| 跨端自建事项云同步 | **通过（协议/单测/混淆/备份清洗已对齐）** | `CloudSyncService.ets` 支持 `/v1/health`、`/v1/sync`、带端口 HTTPS、飞行中二次修改冲突保护与墓碑删除；`obfuscation-rules.txt` 白名单与备份导入清洗重置均已对齐 |
| 手机端非热更新构建与签名 | **通过** | `assembleHap`（`CompileArkTS` + `SignHap`）输出 `entry-default-signed.hap`，含 `ets/widgets.abc`、双卡片与 4 张实况窗 rawfile 图标 |
| Push Kit 云端推送链路 | **真机验收通过** | 服务端 → Push Kit V3 → 真机通知展示与登录过期通知已验证（`v1.7` 前已完成多台真机实测） |
| 课程实况窗（`SCHEDULE`）规范升级 | **代码与构建完成，待白名单满 24h 真机终验** | 已获 AGC `SCHEDULE` 权益入口，新 Debug/Release Profile 已包含 `com.huawei.service.liveView.entry`，`build-profile.json5` 已声明 `Live View Kit`，课前/课中/结束/立即停止与 4 张专用图标已完成并打包；因 AGC 白名单 Push Token 官方要求添加满 24 小时生效，等待生效后完成真机截图验收 |
| 统一认证（`water`）端到端界面 | **代码与单测完成，待真机回归** | 登录、自动填充、多域名 Cookie 清理与过期重置需真机逐项复测 |
| GT6 手表端真机联调 | **代码与分片单测完成，待实机配对验收** | 需按 [docs/watch.md](docs/watch.md) 完成双边 SHA256 指纹互填与独立构建安装 |

---

## 3. 后续待办优先级

### P0：完成实况窗真机 24 小时白名单终验与现网截图

1. 确认白名单设备 Push Token 添加满 24 小时后，在真机系统设置开启 `UniversityToDo` 实况窗权限开关。
2. 安装当前已签名的 `entry-default-signed.hap`，在「设置 → 提醒、实况窗与云推送」依次点击「预览课前样式」「预览课中样式」「立即结束预览」，核验状态栏胶囊、通知中心卡片、锁屏视图、`isMute` 静默行为与点击直达课表。
3. 验收真实课表时间线（课前 30 分钟内 / 课中 / 下课 5 分钟）并截取现网效果图用于应用市场正式权限评审。
4. 验收无误后将当前工作区代码与文档整理提交至 `main` 基线。

### P1：统一认证界面真机端到端回归

1. 官方页面登录后保存会话、手动 Cookie 登录与验证码场景。
2. 保存账密后重进官方页面的自动填充效果。
3. 登录过期推送 → 重新登录恢复 → 服务端状态重置闭环，以及退出登录后水费缓存保留验证。

### P2：GT6 手表真机联调（如本轮需要发布穿戴协同）

按 [docs/watch.md](docs/watch.md) 完成 Wear Engine 授权、双边 64 位 SHA256 指纹互填及 `watch/` 模块安装联调。

### P3：外部校园平台兼容性持续维护

雨课堂、学习通、批改网、正方教务、统一认证与完美校园依赖网页或非公开接口；调整解析器时务必保留原有本地缓存降级保护，切勿用真实 Cookie 编写测试用例或输出日志。

---

## 4. 常见问题速查

| 现象 | 排查要点 |
| --- | --- |
| 安装提示 `9568320: no signature file` | 确认本地签名配置文件有效且安装的是 `entry-default-signed.hap`，构建日志包含 `SignHap` |
| 桌面卡片白屏或提示找不到页面 | 严禁使用热更新产物；执行普通非热更新 `assembleHap`，检查 HAP 内存在 `ets/widgets.abc`（见 [docs/widgets.md](docs/widgets.md)） |
| 实况窗提示未开启或报 `1003500004` / `1003500005` | 核查系统应用实况窗开关、Profile 是否包含 `com.huawei.service.liveView.entry`、以及白名单 Push Token 是否已满 24 小时（见 [docs/live-view.md](docs/live-view.md)） |
| Push Token 未就绪 | 确认 AGC Push Kit 已开通、包名/签名一致、网络正常及系统通知允许，在「设置 → 提醒、实况窗与云推送」刷新 Token |
| 云推送同步失败 | 确认客户端填写公网 `https://` 反向代理地址（而非服务端本地环回地址）、API Key ≥ 32 字符且请求体 ≤ 2 MB（见 [server/README.md](server/README.md)） |

---

## 5. 安全交接清单

下列敏感信息**只能通过安全线下/加密通道单独交接**，严禁写入代码仓库、测试、日志或文档：

- AppGallery Connect（AGC）项目访问权限与实况窗权益审批状态
- Push Kit 服务账号密钥（`server/service-account.json`）
- Debug / Release 签名证书（`.p12` / `.cer`）、Profile（`.p7b`）与口令
- 自建云推送服务端公网访问地址、反向代理配置、SSH 访问方式、`API_KEY` 与 `DATA_ENCRYPTION_KEY` 备份
- 用于外部平台复测的临时测试账号凭证
