# AI红队 & Apex Auditor v4.0 — 新会话一键交接文档

## 1. 当前已完成的核心资产
- **Antigravity 全局插件**：`C:\Users\FELIX\.gemini\config\plugins\apex-auditor\`（v4.0.0，含 `Stop` 自动迭代钩子、全行业验收引擎 `run-acceptance-tools.ps1`、12 大行业红线库、台账自进化 `evolve-audit-rules.ps1`、透明钻盾 `assets/logo.png`）
- **双定时自动化任务**（均已配置完毕）：
  1. `C:\Users\FELIX\.gemini\config\sidecars\ai-red-team-daily\sidecar.json`（每天 08:30：周一至周六每日一开源上 GitHub、周日合集周报、≥4 张零乱码硬核图、16:9 BBC/Kerry 级漫画有声视频、六端同步）
  2. `C:\Users\FELIX\.gemini\config\sidecars\ai-red-team-auto-publish\sidecar.json`（每天 14:00：草稿兜底自动发布）
- **核心脚本与运营规范**：
  - 运营总提示词：`E:\ai创作\apex-auditor-oss\AI_RED_TEAM_DAILY_OPS_PROMPT.md`
  - 16:9 漫画视频成片引擎：`E:\ai创作\apex-auditor-oss\scripts\build-hardcore-video.ps1`（`edge-tts` + `ffmpeg` + 水印 + 极简单行字幕）
  - 微信公众号官方 API 推草稿脚本：`E:\ai创作\apex-auditor-oss\scripts\push-wechat-draft.py`（环境变量 `WECHAT_APPID`=`wx4c672d72db9a86cd`、`WECHAT_APPSECRET` 已配置，IP 白名单 `49.71.155.77` & `82.27.116.174` 已实测 `stable_token` 绿灯通过）
  - 一键 GitHub 用户名迁移脚本：`E:\ai创作\apex-auditor-oss\scripts\migrate-github-user.ps1`
  - Windows 睡眠唤醒任务：`AI-Red-Team-Wake-0825`（08:25）与 `AI-Red-Team-Wake-1355`（13:55）
- **桌面终极一键恢复包**：`C:\Users\FELIX\Desktop\AI红队-ApexAuditor-终极完整版.zip` & `C:\Users\FELIX\Desktop\apex-auditor-oss-v4.0.0.zip`

## 2. 全网 6 大推广账号现状
- **旧 GitHub**：`autospaceking-arch`（因共享代理 IP 触发静默 shadowban 404，已发邮件申诉至 `support@github.com`；用户已在**桌面 Chrome 浏览器**注册了全新 GitHub 账号）
- **微信公众号**：`AI红队`（简介、被关注回复、`开源` 总库回复、官方 API 均已打通）
- **抖音**：`AI红队`（昵称头像已过审生效，首条 16:9 视频 `https://www.douyin.com/video/7717976710561434907` 已上线）
- **B站**：`AI红队`（昵称签名头像已生效，首稿 `https://www.bilibili.com/video/BV1UVCtzJEPK` 已投稿）
- **X (Twitter)**：`@autospaceking`（`AI Red Team · Felix`，置顶首发帖已上线）
- **小红书**：图文首发已上线

## 3. 新会话立即执行的待办任务
1. 使用已安装的 **Chrome DevTools** MCP 连接用户桌面 Chrome 浏览器，读取新 GitHub 账号用户名 `<NewUser>`；
2. 运行 `powershell -NoProfile -ExecutionPolicy Bypass -File "E:\ai创作\apex-auditor-oss\scripts\migrate-github-user.ps1" -NewUser "<NewUser>"` 一键替换全部本地文件、双自动化配置与桌面 ZIP；
3. 在桌面 Chrome 的新 GitHub 账号下创建公开仓库 `apex-auditor`，上传 `E:\ai创作\apex-auditor-oss\` 核心文件、配置 10 个 SEO Topics 并发布 `v4.0.0` Release（附 `apex-auditor-oss-v4.0.0.zip`）；
4. 同步更新微信公众号（`开源` 自动回复）、X（`@autospaceking` 官网链接）、抖音与 B站上的 GitHub 链接为 `<NewUser>/apex-auditor`。
