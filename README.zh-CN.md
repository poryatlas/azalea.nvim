<p align="center">
  <img src="assets/icon.png" width="72" height="72" alt="呆呆兽之井">
</p>
<h1 align="center">Azalea.nvim</h1>
<p align="center">
  <strong>原生优先的 Neovim 配置，以及以 Neovim 为前端的工具目录。</strong>
</p>
<p align="center">
  <a href="README.md">English</a> · <strong>简体中文</strong><br>
  <a href="docs/PRD.zh-CN.md">产品需求</a> · <a href="docs/ROADMAP.zh-CN.md">路线图</a> · <a href="CONTRIBUTING.zh-CN.md">贡献指南</a> · <a href="LICENSE">MIT 许可证</a>
</p>

`poryatlas/azalea.nvim` 得名于城都地区的桧皮镇（Azalea Town），图标为呆呆兽之井。当前处于 `v0.1` 实现前的规格与路线图阶段。

<a name="readme-design"></a>

## 项目设计

1. **原生优先的配置。** 基于 Neovim 0.12+ 和独立的 `folke/lazy.nvim` 从零构建，不继承第三方发行套件。多语言编辑以 C/C++ 为先。默认采用 `mouse = ""`、SSH 下仅复制的 OSC 52、`autoformat = false` 和流畅的大文件阅读模式。双向剪贴板须显式启用。显式绑定可执行文件，保持全局 `PATH`。
2. **外部 Neovim 前端工具。** 通过纯数据、按需启用的 `tools.*` 目录支持独立插件、原生终端 TUI 和单体仓库 `subdir` 客户端。`install.sh --tools <id>` 在插件管理器的数据目录之外管理工具后端和外部检出目录。凭据和领域逻辑由工具负责。`:checkhealth azalea` 进行带超时的被动健康探测，启动 0 个守护进程。

<a name="readme-installation"></a>

## 计划中的安装方式

| 调用 | 行为 |
| --- | --- |
| `sh install.sh --check` | 探测可执行文件兼容性并检查所需绑定。 |
| `sh install.sh --install` | 暂存并验证配置副本，以带时间戳的 ID 备份受影响的 XDG 配置、数据、状态和缓存目录，再进行安装。 |
| `sh install.sh --install --symlink` | 采用相同的备份与验证流程，将配置符号链接到所选检出目录。 |
| `sh install.sh --restore <id>` | 从指定备份恢复受影响的 XDG 目录。 |
| `sh install.sh --tools <id>` | 显式安装一个目录工具。 |

`lazy-lock.json` 记录随附的插件版本。全新安装按锁文件将选定仓库检出到固定提交（不依赖 Git >= 2.19 的部分克隆），或在已检出的目录中针对一次性锁文件副本执行 `:Lazy restore`，使随附锁文件保持只读。按原始 `lazy-lock.json` 验证每个选定仓库的实际 `HEAD` SHA 及可加载性；未启用的 Tier-2 和 Tier-3 条目允许保持缺失。安装或更新期间严禁执行 `nvim --headless "+Lazy! sync" +qa`。设置 `install.missing = false` 和 `checker.enabled = false`，使日常启动的网络 I/O 为零。见[安装脚本约定](docs/PRD.zh-CN.md#installer-contract)。

<a name="readme-platforms"></a>

## Neovim 与平台支持

API 最低要求为 **Neovim >= 0.12.0**，参考版本为 **0.12.6**。参考版本随全部精选插件共同支持的最新稳定版更新。官方 Linux x86-64 预编译 Neovim 要求 `GLIBC_2.34`。优先探测已选定的 Neovim 可执行文件；若预编译二进制无法在旧版 glibc Linux 服务器（例如 glibc 2.32）上运行，再从源码构建受支持的 Neovim 版本并重新运行 `sh install.sh --check`。`lazy.nvim` 默认的部分克隆路径要求 Git >= 2.19，因此 `install.sh` 在旧版 Git 主机上使用兼容的检出路径。

官方 `tree-sitter-cli` 二进制可能要求 `GLIBC_2.35`–`GLIBC_2.39`，官方 Neovim 不附带 C++ 解析器。单独构建或暂存兼容的解析器和查询，使日常编辑无需 `tree-sitter-cli`。见[工具链需求](docs/PRD.zh-CN.md#toolchains)。

<a name="readme-ui"></a>

## 工具控制界面的 Base UI

`poryatlas/devon.nvim` 提供原生布局、树、多语言表格、流式日志、实时筛选和默认选中取消的确认框。Azalea 通过精简的 `lua/azalea/ui/` 桥接层配置 Devon 一次，注册 Core 的 `mini.input` 与 `fzf-lua` 全局交互，并在 `mini.statusline` 中显示 Devon 的单行进度。独立客户端直接使用 `require("devon")`，在 Azalea 中运行时自动沿用宿主样式和进度集成。见 [Base UI 约定](docs/PRD.zh-CN.md#base-ui)与[工具包设计](docs/UI_TOOLKIT_DESIGN.md)。

<a name="readme-plugins"></a>

## 插件分层与本地设置

| 层级 | 独立 Git 仓库数 | 默认状态 |
| --- | --- | --- |
| [Core](docs/PRD.zh-CN.md#tier-1) | 16 | 启用。 |
| [正式支持的可选模块](docs/PRD.zh-CN.md#tier-2) | 12 | 关闭。另有 4 个同仓 `mini.nvim` 模块可按需启用。 |
| [外部工具目录](docs/PRD.zh-CN.md#tier-3) | 4 | 关闭。原生终端 TUI 和单体仓库打包方式新增 0 个仓库。 |

合计 **32 个独立 Git 插件仓库**。Neovim 内置功能、同仓模块、Tree-sitter 解析器产物和外部 CLI 单独记录。在 Git 忽略的 `lua/azalea/local.lua` 中设置 `colorscheme`、`icon_style`、`autoformat`、`features.*`、`tools.*`、`toolchains` 和 `projects`。见[本地配置结构](docs/PRD.zh-CN.md#local-configuration)。

<a name="readme-roadmap"></a>

## 发布里程碑

| 版本 | 重点 |
| --- | --- |
| [v0.1](docs/ROADMAP.zh-CN.md#v01) | 安装脚本、锁定插件、原生编辑器、Base UI、核心编辑与导航、健康检查和 CI。 |
| [v0.2](docs/ROADMAP.zh-CN.md#v02) | C/C++ 智能编辑、独立解析器生命周期、Git 工作流和 Tier-2 模块。 |
| [v0.3](docs/ROADMAP.zh-CN.md#v03) | 工具目录安装、外部前端和 TUI，以及参考单体仓库控制客户端。 |
| [v1.0](docs/ROADMAP.zh-CN.md#v10) | 完整多语言覆盖、平台与 glibc 验证、校准后的预算及稳定约定。 |
| [Future](docs/ROADMAP.zh-CN.md#future) | 扩展平台和目录条目，并在 Neovim `ui2` 脱离实验阶段后评估。 |

<a name="readme-contributing"></a>

## 文档与贡献

- [产品需求](docs/PRD.zh-CN.md) · [English](docs/PRD.md)
- [路线图](docs/ROADMAP.zh-CN.md) · [English](docs/ROADMAP.md)
- [贡献指南](CONTRIBUTING.zh-CN.md) · [English](CONTRIBUTING.md)
- [安全策略](SECURITY.md) · [仓库协作规范](AGENTS.md)

在仓库根目录启用 Git 钩子。

```sh
git config --local core.hooksPath .githooks
```

<a name="readme-license"></a>

## 许可证

[MIT 许可证](LICENSE)。Copyright 2026 Pory Atlas。
