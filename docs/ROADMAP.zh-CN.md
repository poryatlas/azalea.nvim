[English](ROADMAP.md) · **简体中文** · [返回 README](../README.zh-CN.md) · [产品需求](PRD.zh-CN.md)

<a name="roadmap"></a>

# Azalea.nvim 路线图

Azalea.nvim [`v0.1.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.1.0) 于 2026-12-27 面向 Linux x86-64 发布。验收通过的提交见[发布记录](V0.1_RELEASE.zh-CN.md#release-record)。Azalea.nvim [`v0.2.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.2.0) 在同一平台上新增 C/C++ 和 Git 工作流。详见 [v0.2 发布记录](V0.2_RELEASE.zh-CN.md#release-record)。[`v0.3.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.3.0) 新增代码阅读与项目导航功能，详见[迁移指南](V0.3_RELEASE.zh-CN.md#migration)和[验收记录](V0.3_RELEASE.zh-CN.md#release-record)。后续里程碑为计划中的工作。

<a name="roadmap-overview"></a>

## 版本总览

| 版本 | 成果 | 首批目标 |
| --- | --- | --- |
| [v0.1](#v01) | 原生优先的编辑器、可恢复的安装脚本、锁定插件及 Base UI。 | Linux x86-64（glibc） |
| [v0.2](#v02) | C/C++ 智能编辑、Git 工作流及全部 Tier-2 可选模块。 | Linux 参考目标 |
| [v0.3](#v03) | 代码阅读、项目导航与快捷键提示。 | Linux 参考目标 |
| [v1.0](#v10) | 完整语言覆盖、已验证的平台、校准后的预算及稳定约定。 | 已验证的 Linux 和 macOS 目标 |
| [Future](#future) | 扩展平台和目录条目，并评估脱离实验阶段的 `ui2`。 | 以验证结果为准 |

<a name="v01"></a>

## v0.1 — 安装脚本、原生编辑器与 Base UI

<a name="v01-deliverables"></a>

### 交付项

- POSIX 安装脚本支持 `sh install.sh --check`、`--install` 和 `--restore <id>`。默认暂存后复制，提供 `--symlink`，并在仓库检出目录之外（默认 `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`）保留受影响的托管 XDG 配置与插件数据目标的带时间戳备份，同时保持实时 XDG 状态（`undo/`、`shada/`、会话）与缓存目录不动。优先探测所选 Neovim 可执行文件，按需记录源码构建路径和旧版 Git 检出回退路径。
- 基于 Neovim `0.12.0`，以 `0.12.6` 为参考版本。`lazy-lock.json` 锁定前 9 个 [Core 仓库](PRD.zh-CN.md#tier-1)，包括独立的 `folke/lazy.nvim`。将选定仓库检出到锁定 SHA（或针对一次性锁文件副本执行 `:Lazy restore`），按原始随附锁文件验证每个选定仓库的 `HEAD` SHA 和插件可加载性，允许未启用的 Tier-2/Tier-3 条目保持缺失。关闭启动时安装与更新检查。
- 引入 `poryatlas/devon.nvim`，通过精简的 `lua/azalea/ui/` 宿主桥接层配置主题、全局 `mini.input` 与 `fzf-lua` 适配器以及 `mini.statusline` 单行进度。`lazy-lock.json` 将 [Devon `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1) 锁定在提交 `4cf867648d1e94c5e165c9962f5eead3babe3e5f`。提供默认纯键盘 SSH 操作和大文件阅读模式。[工具包设计](UI_TOOLKIT_DESIGN.md)
- 运行 `:checkhealth azalea` 获取被动诊断。CI 检查 shell 语法，并在 Neovim `0.12.0`、`0.12.6` 和 `0.13.0` 上运行隔离测试套件。

复验 `v0.1.0` 时，请检出对应标签，按照[验证指南](../specs/001-v01-foundation/quickstart.md)准备镜像并导出 `AZALEA_PLUGIN_CACHE`。分别将 `NVIM_BIN` 设为各版本可执行文件的绝对路径并导出。在仓库根目录运行 `sh tests/run.sh` 执行离线测试，运行 `sh tests/smoke.sh startup oil health` 检查启动行为，并运行 `python3 tests/pty_osc52_spec.py` 收集 PTY 证据。

<a name="v01-exit-criteria"></a>

### 验收条件

- 验证暂存复制和符号链接安装，恢复原本存在与缺失的路径，并在部署前拒绝不兼容的可执行文件、拉取失败、SHA 不匹配和无法加载的插件。验证日常启动时的零网络 I/O 以及首次运行 `nvim .`。[安装脚本约定](PRD.zh-CN.md#installer-contract)
- 验证 Devon 在刷新与调整尺寸后的树选中与展开状态、CJK 表格高亮和稳定的行选择、输入期间的实时日志，以及 Escape 只触发一次取消回调。分别仅加载 Devon 及启用 Azalea 宿主桥接层运行同一控制台测试夹具。[Base UI](PRD.zh-CN.md#base-ui)
- 在三个 Neovim 版本上通过宿主 PTY 验证连续输入、提交、Escape 取消以及终端焦点和模式恢复。发布 Azalea 前需完成仓库审查并通过托管 CI。[发布记录与验收结果](V0.1_RELEASE.zh-CN.md)
- 分开报告 PTY 仅复制 OSC 52 的证据与无头 CI 结果。测试代表性大缓冲区和纯文本阅读方式。[运行需求](PRD.zh-CN.md#operations)

<a name="v02"></a>

## v0.2 — C/C++ 智能编辑、Git 与 Tier-2 可选模块

<a name="v02-deliverables"></a>

### 交付项

- 固定 `nvim-treesitter` 及其文本对象的 `main` 版本。独立于编辑器暂存兼容的解析器和查询，使编辑时无需 `tree-sitter-cli`。
- 通过 `nvim-lspconfig` 使用原生 `vim.lsp.config` 与 `vim.lsp.enable`，首次 LSP 初始化前注册 `blink.cmp` 补全能力，并通过 `conform.nvim` 显式格式化。默认用 `clangd`，项目可显式启用 `ccls -v=-2`，并保持 `autoformat = false`。
- 使用 `gitsigns.nvim` 处理缓冲区变更块，使用 `vim-fugitive` 处理仓库工作流。交付全部 Tier-2 可选模块，即 **12 个仓库和 4 个同仓 `mini.nvim` 模块**，默认关闭所有开关。
- 空白交互启动时居中显示快捷键提示，按用途对项目快捷键分组，让状态行的信息层次在窄窗口和 256 色终端中清晰可辨。默认界面无需图标字体。
- 有未保存修改时取消会话加载，保留草稿和窗口布局。LSP 悬浮文档支持用 `Esc` 关闭，窄窗口中也能辨认大文件标记和改名后的文件。

<a name="v02-exit-criteria"></a>

### 验收条件

- 在编辑环境没有 `tree-sitter-cli` 时加载 C++ 解析器和查询。验证真实 C/C++ 工作树，包括源码树外的编译数据库、在首次 LSP `initialize` 请求前注册补全能力并在初始化后验证补全、格式化程序的文件名发现，以及保存时不自动格式化。[工具链需求](PRD.zh-CN.md#toolchains)
- 验证单一职责、Tier-2 默认关闭、全局 `PATH` 保持原值，以及补全与增强 diff 不隐式下载原生组件。分别测量冷启动、热启动、首次检索和首次语言操作。[插件矩阵](PRD.zh-CN.md#plugin-matrix)

[v0.2 验收记录](../specs/002-v02-editor/quickstart.md)分别列出三版 Neovim 的离线、PTY / OSC 52、真实语言服务和计时结果。解析器由 `scripts/parsers.lua` 显式构建，普通启动不下载原生组件。

<a name="v03"></a>

## v0.3 — 代码阅读与导航

<a name="v03-deliverables"></a>

### 交付项

- 让快捷键易于发现，保留原生导航选择。允许配置 `gd` 是否优先使用 LSP。支持当前行诊断和显式确认补全。
- 将搜索模式和过滤条件带入替换预览和搜索历史。仅在用户主动操作时导出到 Quickfix。
- 提供最近项目列表和可选的独立会话快照。合并外部变化提醒，逐个审查有冲突的草稿。
- 按需打开只读项目树或符号大纲。支持浮窗与固定侧栏、精简或完整大纲、限制资源用量的预览、按文件分组的引用、逐层浏览调用关系和返回上次分支。
- 保留可恢复安装和离线启动。外部工具目录、`--tools` 和独立客户端不在本版范围内。过渡期保持现有锁定版本，待大纲验收并提供迁移说明后再移除 Aerial。
- 优化响应式欢迎页图案与三层状态行。在 256 色终端中保留清晰可辨的模式颜色，提供四种可选 Nerd Font 样式，默认界面无需图标字体。

<a name="v03-exit-criteria"></a>

### 验收条件

- 验证文件和目录启动、可选键位、未保存草稿保护、折叠恢复、会话排除侧栏和过期请求取消。分别验证语言服务器已就绪和不可用时的 C/C++ 导航。
- 确认临时访问文件保留项目原布局、进入替换预览不改写文件、处理冲突时未经确认不会覆盖草稿。
- 测量启动、首次预览、重开大纲和大文件导航的耗时，包含首屏重绘后立即按键的响应。检查超长行，确认 40 列终端能看到预览目标行并区分同名冲突文件。跨项目切换后新快照不混入上一项目的隐藏文件。分开报告离线测试、直接终端与 tmux、真实 SSH 和语言服务器结果。[验证要求](PRD.zh-CN.md#req-ops-03)

<a name="v10"></a>

## v1.0 — 语言覆盖、平台验证与稳定约定

<a name="v10-deliverables"></a>

### 交付项

- 验证 C/C++、Go、Lua、Python、Markdown、Rust、Shell 和 YAML/JSON/TOML。检查遵循项目配置的工具绑定以及单一诊断来源。
- 发布已验证 Linux 和 macOS 目标的跨平台与 glibc 兼容性矩阵。覆盖兼容的 Linux 预编译版本和旧 glibc 目标上从源码构建的 Neovim。
- 校准启动与 SSH 字节预算，增加 `devon.nvim` 的升级回归检查，并稳定 `install.sh`、`lua/azalea/local.lua` 和 `lua/azalea/ui/` 约定。

<a name="v10-exit-criteria"></a>

### 验收条件

- 记录可复现的启动与 SSH 测量结果，包括 Neovim 构建版本、运行环境、缓存条件和终端场景。以 `nvim --clean` 比较启动耗时，为代表性操作设定 SSH 字节预算。[验证策略](PRD.zh-CN.md#req-ops-03)
- 在已验证目标上检查锁定安装与恢复、真实语言工具和适用的 PTY 场景。升级 `devon.nvim` 之前，重新检查稳定的树节点 ID、尺寸调整时的窗格重绑定、多语言表格字节范围、输入完成行为和状态栏转义。记录不可用的版本或环境及原因。[Base UI](PRD.zh-CN.md#base-ui)

<a name="future"></a>

## Future — 扩展平台与目录条目

<a name="future-deliverables"></a>

### 交付项

- 验证更多平台，并评估 `vim-dadbod-ui`、`kulala.nvim` 和 AI CLI 桥接等目录条目。
- 在 Neovim `ui2` 脱离实验阶段后进行评估。

<a name="future-exit-criteria"></a>

### 验收条件

- 将相同的兼容性、锁定安装、恢复与前端隔离标准应用于新支持的目标和条目。任何默认设置变更之前，依据 Base UI 和 SSH 预算评估 `ui2`。[产品需求](PRD.zh-CN.md)
