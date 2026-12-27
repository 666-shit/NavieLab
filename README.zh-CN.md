# Navie Lab · 你的 AI 项目工作台

**人负责方向和决策，Agent 负责执行和交接。所有核心项目资料留在本地。**

Navie Lab 为一个人长期跟踪多个项目而设计，适合独立开发者、创意工作者、研究者和个人项目管理者。不是另一个聊天机器人，而是各种 AI Agent 都可以使用的共同工作环境。

[English](README.md) · [Agent 安装与接入](docs/AGENT_INSTALL.md) · [架构](docs/ARCHITECTURE.md) · [Agent 操作规范](AGENTS.md)

## 你可以做什么

- 一个窗口查看各项目状态、任务进展、待确认事项和历史活动。
- 让授权的 AI Agent 通过本机 CLI 检索、原子认领任务、登记进度、提交证据与结构化交接，再由你验收。
- 更换模型或 Agent 后，继续使用同一份结构化项目记录。
- 使用本地 SQLite 备份、导出 Markdown/JSON 和可恢复归档，不依赖云账户、模型 Key 或订阅。

当前发布版本为 **v0.2.3**，界面为简体中文。v0.3 计划支持英语与日语。详细功能、快捷键与数据恢复见[使用手册](docs/USER_GUIDE.zh-CN.md)。

## 安装与兼容性

支持 macOS 14+；Apple Silicon (arm64) 已测试，Intel 尚未验证。需要 Git、Xcode/选中的 Swift 5.10+ 工具链、macOS 14+ SDK 和系统自带 Bash 等工具。Windows/Linux/iOS 暂不支持。下载源码与开发工具需要联网，应用核心功能离线可用；不需要 Node.js、Python 后端、Docker 或模型 API Key。

```bash
sw_vers -productVersion
uname -m
xcrun --find swiftc
swift --version
xcrun --sdk macosx --show-sdk-version
git clone https://github.com/666-shit/NavieLab.git
cd NavieLab
./script/test.sh
CONFIGURATION=release ./script/build_and_run.sh --build-only
open "dist/Navie Lab.app"
```

默认安装 `main`（v0.2.3）源码；旧的 `phase1/pulse` 保留为历史预览分支。

构建脚本采用本地临时签名，未经过 Apple 公证。建议从已审查源码自行构建，不要关闭 Gatekeeper，不需要 sudo 或完全磁盘访问。脚本会关闭 SwiftPM 的构建沙箱，因此只构建可信源码。若缺少正确的 Xcode/SDK，请先由用户安装或选定。

## 直接交给 AI Agent 的安装提示词

> 请在我的 Mac 上安装 Navie Lab。读取仓库里的 AGENTS.md 和 docs/AGENT_INSTALL.md，按步骤检查系统及 Swift/SDK，构建 App，运行测试，在临时工作区验证 CLI，然后报告 App 和 CLI 路径。不要访问或修改真实项目数据库，不要上传数据、改变权限或自动配置全局环境。需要安装开发工具时请先告诉我。

CLI 位于 `dist/Navie Lab.app/Contents/MacOS/navie`。应用内「智能体」页展示接入入口。App 关闭后，CLI 仍然可以运行。应用本身不启动外部模型，也不会自动收集其他平台的对话。

## 架构与安全

SwiftUI 图形应用与 navie CLI 共用 NavieCore；核心层以 SQLite 管理项目、任务、资料、修订和日志。支持校验备份、迁移工作区、明文 Markdown 和 JSON 导出。数据库快照不包含附件文件，完整备份需另外复制 Attachments。第一阶段主打 macOS，后续视社区需求考虑 Windows、Linux。

数据库、备份是明文文件，不是加密保险库。具有相应本地文件权限的进程、管理员及获授权的 Agent 仍可访问。外部 AI 是否传输数据取决于外部服务配置。建议使用独立私有工作区、最小权限和可信 Agent。不要将个人数据库、密钥或保密材料放入源码目录及公开日志。

## 未来计划

v0.2.3 新增三视图工作台、任务优先级与到期提醒、任务认领、决策和验收、证据与交接、低开销检索、留言板及迁移恢复。后续继续改进界面、任务依赖、Agent 接入示例和发布打包。

**多语言支持规划：** v0.3 计划支持英语和日语；后续结合用户需求考虑德语、法语、西班牙语、葡萄牙语等更多语言。当前界面仍以简体中文为主。届时也会评估是否值得扩展到其他平台。

欢迎在 Issues 里提交使用体验和可复现的错误报告，请注意删除个人信息。当前源码可公开查看，尚未选定复用/再分发许可证，不代表已经授予无限制开源使用许可。

