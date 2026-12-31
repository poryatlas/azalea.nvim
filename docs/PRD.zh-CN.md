[English](PRD.md) · **简体中文** · [返回 README](../README.zh-CN.md) · [路线图](ROADMAP.zh-CN.md)

<a name="prd"></a>

# Azalea.nvim 产品需求文档

<a name="product-scope"></a>

## 1. 产品范围与状态

`poryatlas/azalea.nvim` 得名于城都地区的桧皮镇（Azalea Town），使用[呆呆兽之井图标](../assets/icon.png)。详见[素材来源与说明](../README.zh-CN.md#readme-license)。代码采用 [MIT 许可证](../LICENSE)。Copyright 2026 Pory Atlas。

Azalea [`v0.1.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.1.0) 提供可恢复的安装脚本、原生编辑器、9 个锁定的 Core 仓库、Base UI 和 `:checkhealth azalea`。Azalea [`v0.2.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.2.0) 引入 C/C++、Git 和全部 Tier-2 可选功能，Core 仓库增至 16 个。Azalea [`v0.3.0`](V0.3_RELEASE.zh-CN.md) 新增只读项目树、代码导航和分开存储的手动与自动项目会话快照。

1. **原生优先的 Neovim 配置。** 基于 Neovim 0.12+ 和独立的 `folke/lazy.nvim` 从零构建，不继承第三方发行套件。多语言编辑以 C/C++ 为先，提供纯键盘 SSH 操作、显式格式化和工具链绑定、流畅的大文件阅读，以及位于 `lua/azalea/ui/` 的精简 Base UI 宿主桥接层。
2. **项目导航。** 通过 Devon 树浏览文件或使用 fzf-lua 搜索。按需追踪调用和引用，复用原生跳转和标记。保持显式工具绑定，避免后台扫描。

<a name="native-editor"></a>

## 2. 平台与原生编辑器

### REQ-CORE-01

API 最低要求为 **Neovim >= 0.12.0**，参考版本为 **0.12.6**。将已验证的 **0.13.0** 作为可选升级版本。待精选插件共同支持新版本后再更新参考版本。官方 Linux x86-64 预编译 Neovim 要求 `GLIBC_2.34`。安装前优先探测所选 Neovim 可执行文件的兼容性；若在旧版 glibc Linux 服务器（例如 glibc 2.32）上探测失败，再提供并记录从源码构建受支持 Neovim 版本的路径。`lazy.nvim` 默认的部分克隆路径要求 Git >= 2.19，因此 `install.sh` 在旧版 Git 主机上使用兼容的 Git 检出路径。

| 原生能力 | 默认行为或显式操作 |
| --- | --- |
| 编辑 | `gc` 和 `gcc` 注释，Visual 模式的 `an` 和 `in` AST 增量选区，大写标记 `mA`–`mZ`，以及持久化 `undofile`。 |
| LSP 与列表 | 原生 `vim.lsp.config`、`vim.lsp.enable`、`vim.diagnostic`、quickfix 和位置列表。 |
| 撤销 | `<leader>uu` 按需执行 `:packadd nvim.undotree`。只允许在关闭 `readonly` 的普通可修改缓冲区使用，因为即使设为 `readonly`，Undotree 中移动光标仍会改变撤销状态。 |
| 差异 | 原生 diff 使用 `inline:char,linematch:40`。记录 `:packadd nvim.difftool` 的用法，并建议在独立标签页使用。 |
| 外部变化 | 合并冲突提醒，按需用 `<leader>fc` 查看。待处理草稿与最近 100 条已处理事件分开保存在内存中。主动打开原生 Diff 时才为对比读取完整磁盘文件。重载前默认选中取消，确认后重新检查两侧版本。读取失败时恢复草稿。若读到其他版本，将草稿设为只读，防止后续普通 `:write` 覆盖磁盘上的新版本。 |
| 代码位置 | 唯一的定义或实现直接跳转，用 `<leader>cp` 原地预览。再按一次进入同一请求的结果。等待时按 `Esc` 或离开原窗口可取消。引用保留列表，调用关系保留树形视图。仅按 `Alt-q` 时将选中的搜索结果、引用或实现导出到 Quickfix。 |
| C/C++ 头源切换 | `<leader>ch` 先询问 clangd。回退时查同目录和 `src/`、`include/` 镜像路径。若都找不到，且源文件前 8 KiB 明确包含对应头文件，也支持 `include/` 下多一层包名目录。避免递归扫描。 |
| 会话与终端 | 用 `<leader>ss` 通过 `:mksession` 保存项目会话，用 `<leader>sl` 加载。执行会话脚本前检查未保存的修改，包括隐藏和未命名的缓冲区。发现修改时指出相应缓冲区，保留布局、光标和选项。用 `<leader>fp` 打开项目或恢复最近的会话，切换前同样检查草稿。跨项目切换成功后，将新项目外已隐藏且未修改的普通文件移出缓冲区列表，保留内存内容、可见分屏和混合项目参数。在 `stdpath("state")/azalea/recent.json` 保存最近 30 个项目根目录。用 `<leader>tt` 切换同一个 `:terminal` 分割窗口。 |
| 终端界面 | SSH 默认使用纯键盘和仅复制的 OSC 52。提供大文件阅读模式。实验性 `vim._core.ui2` 保持关闭。 |

<a name="installer-contract"></a>

## 3. 安装脚本与插件锁文件

### REQ-INSTALL-01

`install.sh` 是轻量的 POSIX shell 入口。每项操作都报告结果，失败时给出可执行的诊断信息。

| 命令 | 约定 |
| --- | --- |
| `sh install.sh --check` | 以只读方式探测所选 Neovim 可执行文件、版本、Git 版本、平台和所需的工具绑定。报告缺失或不兼容的输入，并在探测失败时给出源码构建或旧版 Git 回退路径。 |
| `sh install.sh --install` | 在暂存区验证配置和锁定插件，默认以副本方式部署。替换前，在仓库检出目录之外（默认 `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`）用带时间戳的恢复 ID 备份受影响的托管 XDG 配置与插件数据目标（`$XDG_CONFIG_HOME/$NVIM_APPNAME` 与 `$XDG_DATA_HOME/$NVIM_APPNAME/lazy/<name>`），保持实时 XDG 状态（`undo/`、`shada/`、会话）与缓存目录不动。 |
| `sh install.sh --install --symlink` | 采用相同的验证和备份流程，将配置链接到选定的检出目录。 |
| `sh install.sh --restore <id>` | 验证备份记录，将记录中的托管 XDG 配置与插件数据目标恢复为原先状态，同时保留实时 XDG 状态与缓存目录。 |
| `sh install.sh --tools <id>` | 保留的历史提案，不在 v0.3 范围内。当前版本未提供该命令。 |

使用符号链接安装时，先运行 `sh install.sh --check --symlink` 检查检出目录中的配置。离线安装时，通过 `--plugin-cache <dir>` 指定 16 个 Core 及已选 Tier-2 仓库的裸镜像目录。[完整验收](../CONTRIBUTING.zh-CN.md#contributing-verification)使用 28 个镜像。

解析生效的 XDG 路径，例如默认配置目录 `~/.config/nvim`。暂存与验证使用隔离的 XDG 根目录。带时间戳的备份存放在仓库检出目录之外（默认 `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`）。记录受影响路径原本是缺失、目录、普通文件还是符号链接（包括悬空链接），使恢复操作可以还原原来的布局，包括移除安装新增的路径。验证所有恢复目标，保留无关的 XDG 条目。暂存或验证失败时保留当前安装。部署失败时必须保留带时间戳的备份以供恢复。

暂存验证使用隔离的 XDG 目录，并保留目标 `NVIM_APPNAME`，因此按应用名选择的可选插件与实际启动时一致。安装器会核对所选仓库和提交，若插件初始化报错或验证期间清单发生变化，则在写入目标目录前终止。

### REQ-INSTALL-02

将 `lazy-lock.json` 纳入 Git，记录插件的完整提交 SHA，包括用于引导独立 `folke/lazy.nvim` 的版本。由于上游 `:Lazy restore` 只更新已安装仓库且会改写其配置的锁文件，全新安装应按随附锁文件显式克隆并检出选定仓库的固定提交（采用不依赖 Git >= 2.19 部分克隆的检出路径）。对已检出目录执行 `:Lazy restore` 时，将 `lazy.nvim` 指向一次性锁文件副本，使随附 `lazy-lock.json` 严格只读。在暂存区按原始随附 `lazy-lock.json` 核对每个选定仓库的实际 `HEAD` SHA 及可加载性；未启用的 Tier-2 和 Tier-3 条目允许保持缺失。选定检出缺失或不匹配、拉取失败、选定插件无法加载时，安装必须失败。在经审查的插件升级中显式更新 `lazy-lock.json`。

安装或更新期间严禁执行 `nvim --headless "+Lazy! sync" +qa`。该命令可能删除旧目录、升级到锁定版本之后的提交、改写 `lazy-lock.json`，并在 Git 拉取失败后仍以 0 退出。部署前必须从暂存配置取得版本与可加载性的验证证据。

在 `lazy.nvim` 中设置 `install.missing = false` 和 `checker.enabled = false`。日常启动加载已安装的插件，网络 I/O 为零。解析器产物和外部可执行文件兼容性单独记录。

<a name="base-ui"></a>

## 4. 外部工具控制界面的 Base UI

### REQ-UI-01

| 组件 | 职责 |
| --- | --- |
| `poryatlas/devon.nvim` 窗口与动作 | [Devon `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1) 要求 Neovim `>= 0.12.0`，无第三方运行时依赖。负责原生 `popup`、`split`、响应式 `layout` 和由动作定义驱动的 `help`。控制台缓冲区的局部键位 `g?` 打开帮助，保留原生反向搜索 `?`。 |
| Devon 数据视图与控件 | `tree` 按稳定的后端 ID 保留展开与选中状态。`table` 使用稳定行 ID、显示格宽布局和 UTF-8 字节范围 extmark。`log` 有界批量写入流式输出并保持阅读视口。原生缓冲区支持 `/` 搜索、内部寄存器 `yy` 复制和显式 `"+y` OSC 52 复制。`devon.yank` 在显式操作时复制原始值。`prompt` 使用 `filetype = "devon_prompt"`，在文本锁之外派发筛选变更（避免 `E565`），并在提交时读取当前缓冲区以保留快速输入的字符。`confirm` 默认选中取消。两者都同步返回句柄。从终端输入模式（`t`）打开的提示框进入插入模式（`i`）并接受连续输入。提交或按 Escape 取消均只触发一次回调，并返回原终端窗口与缓冲区的终端普通模式（`nt`）。调用 `handle:cancel()` 取消时，输入框执行一次 `done(nil)`，确认框执行一次 `done(false)`。 |
| 全局 `vim.ui.input` 与 `vim.ui.select` | 使用 Core 的 `mini.input` 提供全局浮动 `vim.ui.input` 输入（等待用户提交期间保持编辑器事件和后台子进程日志持续输出）。以 `{ no_hide = true }` 注册 Core 的 `fzf-lua`，使 Escape 恰好回调一次 `(nil, nil)`。两个适配器均不新增仓库。 |
| 通知与进度 | Devon 将一次性消息委托给配置的通知渲染器，并按键跟踪并发进度。单行 `mini.statusline` 段显示最近更新的条目及其他活动条目的数量。此段显示 LSP 和工具操作进度，并转义字面 `%`。`mini.statusline.section_lsp()` 只显示已附加的客户端数量。可选的 `mini.notify` 使用紧凑无边框样式，并设 `lsp_progress.enable = false`，以避免同名客户端的进度令牌冲突。 |

窄屏下精简状态行，保留易于辨认的 Oil、Aerial、Git 索引和共享终端标识。常规文件预留一列符号，避免诊断或 Git 标记出现时正文横移。使用 Catppuccin 时提高补全选中项的对比度。欢迎页使用无斜体的标准 Unicode 图案，展示花树、Azalea 字标和石井，提供显示宽度安全的 ASCII 回退，并保持背景透明。在真彩色和 256 色终端中，即使 `background` 与实际配色不一致，也应从当前配色方案生成三层状态行底色和清晰可读的语义标记，包括模式颜色。显式设置状态行背景，避免继承反显属性。平直样式和相连样式（`powerline`、`slant`、`blocks`）保持底色连贯，`bubbles` 则在色块之间留出间隙，露出画布底色。文件名和状态标记优先于长 Git 分支名和符号上下文等次要信息。

大文件模式显示 `[Large]`，与只读标志分开。窗口工作目录内的文件使用相对路径，Oil 改名后也遵守此规则，窄分屏中只显示文件名。可在源窗口或悬浮窗内按 `Esc` 关闭 LSP 悬浮文档，保留用户已有的按键映射。

全局 `vim.o.winborder` 保持默认未设置值 `""`。锁定的 `folke/lazy.nvim` `v11.17.5` 的 `lazy_backdrop` 会继承全局选项，非空边框会使遮罩缩框。默认空值也保留可选 Tier-3 `leetcode.nvim` 所用 `NuiLayout` 容器的布局。Devon 为每个浮窗显式指定边框，Azalea 分别为 Devon 可见浮窗、`mini.input`、Blink、诊断浮窗和 Git 变更块预览设置 `"rounded"`。Devon 对结构容器以及屏幕过小时无法容纳边框的浮窗使用 `"none"`。[工具包设计](UI_TOOLKIT_DESIGN.md)

### REQ-UI-02

宿主桥接接口位于 `lua/azalea/ui/init.lua`，主题配置位于 `lua/azalea/ui/theme.lua`。

[锁定的 Devon 版本](V0.1_RELEASE.zh-CN.md#devon)提供第 2 级 API。宿主初始化和 `:checkhealth azalea` 共用同一套兼容性检查。要求 `devon.api_level >= 1`，并用 `devon.has(...)` 逐项检查 `layout`、`tree`、`table`、`log`、`prompt`、`confirm`、`actions`、`status` 和 `buf`。其中 `devon.help` 对应 `actions`，`devon.yank` 对应 `buf`。直接调用 `popup` 或 `split` 的客户端还需检查 `win`。

| 接口 | 约定 |
| --- | --- |
| `ui.setup(opts?)` | 幂等的宿主初始化。兼容性检查通过后，调用一次 `require("devon").setup({ border = "rounded", help_key = "g?", icons = ..., highlights = ..., on_status_change = ... })`。回调触发 `mini.statusline` 重绘。`register_ui_input` 和 `register_ui_select` 默认均为 `true`，控制 Core 全局适配器的注册。 |
| `ui.theme` | 提供与 `catppuccin-mocha` 一致的 `Devon*` 语义高亮链接，回退至清晰可读的原生 `default`。将宿主的 `icon_style` 值 `"ascii"` 和 `"glyph"` 分别映射到 Devon 的 `"ascii"` 和 `"nerd"` 图标预设。 |
| `ui.notify(text, level?, opts?)` | 委托 `devon.notify(...)` 处理一次性消息和带键的进度更新。 |
| `ui.status(opts?)` | 委托 `devon.status(opts)`。`mini.statusline` 段传入 `{ escape_statusline = true }`。 |

`clients/nvim/` 下的独立客户端在插件规格中声明 `dependencies = { "poryatlas/devon.nvim" }`，并直接调用 `require("devon")`。客户端检查 `devon.api_level` 和 `devon.has(...)`，在缺少能力时给出可执行的升级指引，并使用 `"<client>:<op>"` 进度键。只有宿主调用 `devon.setup()`。客户端可使用 Devon 默认值独立于 Azalea、Catppuccin、`fzf-lua` 和 `lazy.nvim` 运行，在 Azalea 中自动共享宿主样式和进度槽。

<a name="plugin-matrix"></a>

## 5. 精选插件矩阵

### REQ-CORE-02

只统计去重后的 Git 插件仓库。矩阵包含 **16 个 Core + 12 个 Tier-2 可选 + 4 个 Tier-3 目录仓库 = 32 个仓库**。Neovim 内置功能、`mini.nvim` 同仓模块、Tree-sitter 解析器产物和外部 CLI 单独记录。

<a name="tier-1"></a>

#### Tier 1 — Core（16 个仓库）

安装器默认准备全部 Core 仓库，具体启用条件由各自职责与本地设置决定。从 `v0.3.0` 起，如需用 `-` 编辑目录，请显式开启 `features.oil`。第 1–9 个仓库随 `v0.1` 交付，第 10–16 个仓库随 `v0.2` 交付。

| 序号 | 仓库 | 职责与配置 |
| --- | --- | --- |
| 1 | `folke/lazy.nvim` | 独立插件管理器，设置 `install.missing = false` 和 `checker.enabled = false`。 |
| 2 | `nvim-mini/mini.nvim` | 5 个 Core 模块。`mini.surround` 使用 `gs`。`mini.statusline` 添加单行 LSP 和操作进度段。`mini.icons` 默认 `style = "ascii"`，可选 `"glyph"`。`mini.bufremove` 使用 `<leader>bd`。`mini.input` 提供浮动 `vim.ui.input`。 |
| 3 | `poryatlas/devon.nvim` | `v0.2.1` 提供原生窗口、布局、键盘帮助、树、表格、流式日志、实时筛选、确认框、显式复制和共享进度。详见 [Base UI 约定](#base-ui)与[工具包设计](UI_TOOLKIT_DESIGN.md)。 |
| 4 | `folke/which-key.nvim` | 默认不自动触发。用 `<leader>?` 查看分组，可选开启普通模式的 Space 延迟提示。隐藏空分组。 |
| 5 | `catppuccin/nvim` | 默认 RGB 深色配色为 `catppuccin-mocha`。在 `VimEnter` 或 `OptionSet termguicolors` 确认真彩色后应用，原生 `default` 为回退。`colorscheme` 未设置或指定任意 `catppuccin*` 变体（`catppuccin`、`catppuccin-mocha`、`catppuccin-macchiato`、`catppuccin-frappe`、`catppuccin-latte`）时保持启用，仅当 `local.lua` 选择非 Catppuccin 配色时自动设置 `enabled = false`。 |
| 6 | `folke/flash.nvim` | 只在普通模式使用 `<leader>j` 显示跳转标签。设置 `modes.char.enabled = false` 和 `modes.search.enabled = false`。调用时加载。 |
| 7 | `ibhagwan/fzf-lua` | 搜索文件、文本、缓冲区、符号，并以 `{ no_hide = true }` 提供 `vim.ui.select`。显式绑定 `fzf`、`rg` 和 `fd`，在 Git 仓库内以仓库根目录为检索 cwd。 |
| 8 | `stevearc/oil.nvim` | 过渡期仍随 Core 安装。开启 `features.oil` 后可用 `-` 编辑目录。`nvim .` 由 Devon 项目树接管。 |
| 9 | `MagicDuck/grug-far.nvim` | 通过 `<leader>fr` 或原有的 `<leader>sr` 打开项目替换预览。项目搜索中按 `Alt-x` 会保留查询词（包括字面量换行）、匹配方式、目录和过滤条件。 |
| 10 | `nvim-treesitter/nvim-treesitter` | 使用 `main` 和 `lazy = false`，提供高亮、折叠与查询。预编译或暂存的解析器采用独立的生命周期。 |
| 11 | `nvim-treesitter/nvim-treesitter-textobjects` | 使用 `main`，独占 AST 文本对象 `af`、`if`、`ac`、`ic`、`aa` 和 `ia`。 |
| 12 | `neovim/nvim-lspconfig` | 为原生 `vim.lsp.config` 与 `vim.lsp.enable` 提供服务端定义。C++ 默认用 `clangd`，项目可显式覆盖为 `ccls -v=-2`。 |
| 13 | `saghen/blink.cmp` | `v1.x` 补全。首次 LSP `initialize` 前注册补全能力。设 `fuzzy.prebuilt_binaries.download = false`，使用经验证的 glibc-2.17+ Rust 匹配器或显式回退至 Lua。 |
| 14 | `stevearc/conform.nvim` | 以 `<leader>cf` 显式格式化，默认 `autoformat = false`。C/C++ 走 stdin 并以 `-assume-filename` 传入真实文件名。禁用隐式 LSP 回退。 |
| 15 | `lewis6991/gitsigns.nvim` | 在 `BufReadPre` 注册变更块标记、导航、暂存/重置/预览和按需 blame，大文件降级。 |
| 16 | `tpope/vim-fugitive` | 提供 `:Git`、`:Gclog`、`:Gdiffsplit` 和 `:Git difftool --name-status`，搭配原生 `inline:char,linematch:40` diff。 |

<a name="tier-2"></a>

#### Tier 2 — 正式支持的可选模块（12 个仓库和 4 个同仓模块）

默认全部关闭，在 `lua/azalea/local.lua` 中通过 `features.*` 启用。`plenary.nvim` 和 `nui.nvim` 依赖仅限 Tier 3。

| 同仓模块（新增 0 个仓库） | 职责与配置 |
| --- | --- |
| `mini.ai` | 补充文本对象。使用 `aN`/`iN` 和 `aL`/`iL`，保留原生 Visual 模式的 `an`/`in`。 |
| `mini.pairs` | 自动补全成对符号。 |
| `mini.tabline` | 缓冲区标签。 |
| `mini.notify` | 紧凑无边框的一次性通知，设置 `lsp_progress.enable = false`。 |

| 序号 | 新增仓库 | 职责与配置 |
| --- | --- | --- |
| 1 | `folke/ts-comments.nvim` | 根据语法上下文选用注释字符串，沿用原生注释映射。 |
| 2 | `stevearc/quicker.nvim` | 增强 quickfix 显示，设置 `ft = "qf"` 和 `highlight.load_buffers = false`。 |
| 3 | `nvim-treesitter/nvim-treesitter-context` | 提供语法上下文，设置 `max_lines = 3` 并提供显式开关。 |
| 4 | `MeanderingProgrammer/render-markdown.nvim` | 设置 `ft = "markdown"`，在 `icon_style = "ascii"` 时应用由 Azalea 维护的 ASCII 标记配置覆盖（避免私用区字形），并提供 `:RenderMarkdown buf_toggle`。 |
| 5 | `stevearc/aerial.nvim` | 过渡期可按需启用，兼容 `:AerialToggle` 和 `:AerialOpen`。内置大纲使用 `<leader>co`。 |
| 6 | `j-hui/fidget.nvim` | 可选 LSP 进度界面。启用后接管状态栏的 LSP 进度，工具操作进度仍留在状态栏。关闭它的通知覆盖。 |
| 7 | `folke/lazydev.nvim` | 支持 Neovim Lua 开发。 |
| 8 | `dchinmay2/clangd_extensions.nvim` | 通过 `p00f/clangd_extensions.nvim` 的镜像提供可选 `clangd` 操作。只统计所选镜像。 |
| 9 | `rafamadriz/friendly-snippets` | 可选补全片段。显式验证 C++ `#guard`，因为开头的 `#` 可能干扰基于关键词的展开。 |
| 10 | `mfussenegger/nvim-lint` | 对尚未由 LSP 提供的诊断显式启用检查器。 |
| 11 | `esmuellert/codediff.nvim` | `v4.x` 显式增强 diff，移除 `nui.nvim` 依赖后使用原生界面。设置 `VSCODE_DIFF_NO_AUTO_INSTALL=1` 与 `CODEDIFF_WATCHER_NO_AUTO_INSTALL=1`，并预检 `libgomp.so.1`。 |
| 12 | `mason-org/mason.nvim` | 设置 `PATH = "skip"`，仅在 glibc 兼容的主机上手动执行 `:Mason`，不包含任何自动安装集成。 |

在所用配置的 `features` 中启用开关。新仓库需按原模式重装，关闭开关后原有检出可保留在磁盘上。用 `:TSContext toggle`、`:RenderMarkdown buf_toggle` 和 `:AerialToggle` 控制各视图。用 `:ClangdAST` 查看 clangd 的语法树。仅在没有已附加 LSP 的 Shell 缓冲区中显式运行 `:AzaleaLint`，它调用 `shellcheck`。Blink `v1.10.2` 使用 Lua 匹配器。CodeDiff `v4.2.2` 需在确认依赖后手动构建引擎或显式运行 `:CodeDiff install` 并重启。Mason 只通过 `:Mason` 手动使用。

<a name="tier-3"></a>

#### Tier 3 — 外部 Neovim 前端工具目录（4 个仓库）

以下预留条目不属于 v0.3，保持禁用。当前安装脚本不会安装它们。

| 仓库或集成 | 职责与配置 |
| --- | --- |
| `pwntester/octo.nvim` | 拉取请求与议题工作流。依赖 `nvim-lua/plenary.nvim`，以 `picker = "fzf-lua"` 复用 `fzf-lua`，设置 `file_panel = { icons = false }`（或接入 Core 的 `mini.icons` 回调）以确保不依赖 `nvim-web-devicons`，将 `gh_cmd` 绑定到已解析的 `gh` 可执行文件，在命令调用时执行 `setup()`。`gh-tui-tools/gh-review.nvim` 是仅用于评审拉取请求的零依赖备选，不计入矩阵。 |
| `kawre/leetcode.nvim` | 依赖 Tier-3 的 `nvim-lua/plenary.nvim` 和 `MunifTanjim/nui.nvim`，复用 Core 的 `fzf-lua`。在空会话中执行 `:Leet` 启动。 |
| `nvim-lua/plenary.nvim` | 因上游逐步结束维护，共享依赖严格限制在 Tier 3。仅计一次。 |
| `MunifTanjim/nui.nvim` | 固定为 `0.4.0`，提交 `f535005e6ad1016383f24e39559833759453564e`。仅作为可选 `leetcode.nvim` 的依赖，限定在 Tier 3。 |
| 原生终端 TUI | 通过原生 `:terminal` 运行显式绑定的外部程序，例如 `lazygit`。新增 0 个插件仓库。 |
| 单体仓库 `subdir` 客户端 | 目录条目声明固定的 `commit`（完整 SHA）与相对 `subdir`。`install.sh --tools <id>` 管理后端和外部检出目录，并在验证 `HEAD` 与固定提交一致后使用 `dir = "<checkout>/clients/nvim"` 加载经验证的客户端。客户端声明 `dependencies = { "poryatlas/devon.nvim" }` 并直接调用 `require("devon")`。打包方式本身新增 0 个插件仓库。 |

<a name="local-configuration"></a>

## 6. 本地配置与单一职责

从 Git 忽略的 `lua/azalea/local.lua` 加载可选覆盖。文件缺失时由 Core 提供同样的默认值。该文件返回包含以下字段的 Lua 表。

| 字段 | 默认值与约定 |
| --- | --- |
| `colorscheme` | 默认未设置（确认真彩色终端后默认使用 `catppuccin-mocha`）。选择任意 `catppuccin*` 变体时保持 Core 的 Catppuccin 插件启用并遵守真彩色门控；选择非 Catppuccin 配色时禁用 Core 的 Catppuccin 插件规格并应用指定配色。 |
| `icon_style` | 默认 `"ascii"`，可显式选择 `"glyph"`。 |
| `statusline.style` | 默认 `"powerline"`。设置 `icon_style = "glyph"` 时可选 `"powerline"`、`"slant"`、`"bubbles"` 或 `"blocks"`。ASCII 模式始终使用平直色块。无效值产生警告并回退到默认值。 |
| `autoformat` | 默认 `false`。仅显式启用后，才在保存普通可写 C/C++ 文件前格式化。跳过大文件和纯文本阅读。 |
| `largefile` | 可选阈值表 `{ max_bytes = 1048576, max_lines = 25000 }`（1 MiB 或 25,000 行，含边界），控制自动大文件阅读分级。 |
| `features.*` | 默认均为 `false`。包括 12 个可选仓库、4 个同仓模块、`osc52_bidirectional`、`oil` 和 `window_keys`。窗口增强增加普通模式 `Ctrl-H/J/K/L`、`<leader>-`、`<leader>\|` 和 `<leader>we`。 |
| `browser` | `layout` 支持 `shared`、`stacked`。`follow` 支持 `gentle`、`static`、`full`。均默认使用首项。`sources` 按文件类型设置 `treesitter`（默认）或 `lsp` 优先，首选不可用时尝试另一个。 |
| `browser.kinds` | 可按文件类型指定精简大纲保留的符号种类，例如 `cpp = { "Namespace", "Class", "Struct", "Function", "Method", "Field" }`。使用 LSP 符号种类名或 `TypeAlias`。按 `a` 查看当前数据源提供的全部结果。 |
| `navigation.gd` | 默认 `lsp` 在 LSP 连接时设置缓冲区键位，保留已有映射。没有客户端支持定义查询时沿用 Vim 原生行为。选择 `native` 可保留原生 `gd`，改用 `<leader>cd` 跳转到 LSP 定义。 |
| `completion.confirm` | 默认 `ctrl-y`。设置 `enter` 或 `tab` 后也可用对应键确认。候选停留 300 ms 后显示文档。 |
| `keyhelp` | `auto_popup` 默认关闭。`delay` 默认 400 ms。`<leader>fk` 的 `level` 可选 `minimal`、`standard`（默认）和 `extended`。 |
| `sessions` | `auto_save` 和 `auto_restore` 互相独立，默认关闭。仅在无参数启动、以目录启动或成功恢复会话后启用退出快照。退出时还需有打开的文件。无参数交互启动时，自动恢复选取较新的可读存档，时间相同时优先手动存档。`<leader>ss` 和 `<leader>sl` 只操作手动存档。 |
| `tools.*` | 保留 `octo`、`leetcode` 和 `lazygit` 旧开关，默认均为 `false`，没有对应运行入口。 |
| `toolchains` | 可选的已声明主机可执行文件路径映射（如 `clangd`、`clang_format`、`fzf`、`rg`、`fd`、`gh`），直接传给调用方而不修改全局 `PATH`。 |
| `managed` | 默认空表。按工具名声明本地托管产物，需提供绝对路径 `path`、`platform`（如 `Linux-x86_64`）、最低 `glibc`（如 `2.34`）和来自可信来源的 64 位十六进制 `sha256`。验证失败会停用该绑定。 |
| `projects` | 可选的受信任项目覆盖映射（按项目根路径索引，加载时展开并规范化），使用 `toolchains = { ... }` 配置普通 CLI 可执行文件（如 `rg`、`fd`、`fzf`、`git`、`clang_format`），并使用结构化条目配置语言服务端，例如 `cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } }`。 |

```lua
return {
  colorscheme = nil,
  icon_style = "ascii",
  statusline = { style = "powerline" },
  autoformat = false,
  largefile = {
    max_bytes = 1048576,
    max_lines = 25000,
  },
  browser = { layout = "shared", follow = "gentle", sources = {}, kinds = {} },
  navigation = { gd = "lsp" },
  completion = { confirm = "ctrl-y" },
  keyhelp = { auto_popup = false, delay = 400, level = "standard" },
  sessions = { auto_save = false, auto_restore = false },
  features = {
    oil = false,
    window_keys = false,
    mini_ai = false,
    mini_pairs = false,
    mini_tabline = false,
    mini_notify = false,
    ts_comments = false,
    quicker = false,
    treesitter_context = false,
    render_markdown = false,
    aerial = false,
    fidget = false,
    lazydev = false,
    clangd_extensions = false,
    friendly_snippets = false,
    nvim_lint = false,
    codediff = false,
    mason = false,
    osc52_bidirectional = false,
  },
  tools = {
    octo = false,
    leetcode = false,
    lazygit = false,
  },
  toolchains = {
    -- clangd = "/usr/bin/clangd",
    -- clang_format = "/usr/bin/clang-format",
    -- gh = "/usr/bin/gh",
  },
  managed = {
    -- clang_format = {
    --   path = "/path/to/clang-format",
    --   platform = "Linux-x86_64",
    --   glibc = "2.34",
    --   sha256 = "<trusted 64-digit hexadecimal digest>",
    -- },
  },
  projects = {
    -- ["~/src/example-cpp"] = {
    --   toolchains = { rg = "/usr/bin/rg" },
    --   cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } },
    -- },
  },
}
```

| 范围 | 单一职责约定 |
| --- | --- |
| 文本对象 | Neovim 负责 Visual 模式的 `an`/`in`，Tree-sitter 文本对象负责 `af`/`if`/`ac`/`ic`/`aa`/`ia`，可选的 `mini.ai` 使用无冲突的映射。 |
| 界面、表格与消息 | Devon 负责控制台内控件、原生缓冲区数据视图及带键的进度。Azalea 宿主桥接层配置 Devon 一次，并注册 Core 全局交互适配器。一次性通知只选择一个渲染器，LSP 进度只选择一个显示位置。 |
| Git 与差异 | Gitsigns 负责缓冲区变更块，Fugitive 负责仓库 Git 命令和历史，原生 diff 为默认展示。CodeDiff 为显式启用的增强查看器。 |
| 列表与替换 | 原生 quickfix 和位置列表作为统一结果列表。Fzf-lua 负责检索，Quicker 增强 quickfix 的显示，Grug Far 负责多文件预览与选择性替换。 |
| 语言支持与工具 | 使用单一补全前端，每次格式化只调用一个格式化程序，每条诊断规则只有一个来源。Tier-3 依赖（含 `plenary.nvim` 和 `nui.nvim`）仅限 Tier-3 插件规格与运行路径。 |

<a name="toolchains"></a>

## 7. 工具链与语言支持

### REQ-TOOL-01

依次检查受信任的项目覆盖、已声明的主机可执行文件和已验证的托管产物。仅在三者均未设置时，只读查找主机 `PATH`。任意一级显式绑定损坏时立即停止解析。将选定的可执行文件和参数直接传给调用方，把环境变更限制在子进程内。保持编辑器的全局 `PATH`。通过 `:checkhealth azalea` 报告缺失或不兼容的命令以及版本或路径漂移。托管二进制在使用前通过平台、ABI 和摘要检查。用户需事先准备产物，并在受信任的配置中声明。不会自动信任 Mason 安装的程序。

托管工具校验通过 LuaJIT FFI 读取主机 glibc 版本，用系统 GNU `sha256sum` 比对可执行文件。平台和最低 glibc 要求取自受信任的本地声明。动态库依赖需另行确认。

### REQ-TOOL-02

将解析器构建与编辑分离。不同的官方 `tree-sitter-cli` 二进制可能要求 `GLIBC_2.35`–`GLIBC_2.39`，官方 Neovim 不附带 C++ 解析器。将预编译或暂存的解析器与固定 Tree-sitter 版本中的兼容查询配对。在编辑环境没有 `tree-sitter-cli` 的情况下验证解析器 ABI、查询加载及 C++ 高亮和折叠。解析器编译与下载均在显式安装阶段执行。

`v0.2` 先支持 C/C++。默认使用 `clangd`，遵循项目编译数据库和格式化配置，包括源码树外的构建目录。允许项目显式绑定 `ccls -v=-2`。使用原生 LSP 生命周期、`nvim-lspconfig` 的服务端定义、初始化前注册的 `blink.cmp` 补全能力，以及通过 `conform.nvim` 调用的单一格式化程序。缺少格式化工具时报告诊断，不回退到 LSP。`v1.0` 验证 C/C++、Go、Lua、Python、Markdown、Rust、Shell 和 YAML/JSON/TOML。

<a name="external-tools"></a>

## 8. 外部 Neovim 前端工具（暂缓的设计）

### REQ-FE-01

工具目录采用纯数据，与编辑器核心解耦。条目声明 ID、后端绑定、客户端包或终端入口、可选的单体仓库 `subdir` 与固定 `commit`（完整 SHA）、兼容性要求、激活命令和带超时的健康探测。通过 `install.sh --tools <id>` 安装选定工具。按 `lazy-lock.json` 恢复独立 Git 插件。外部管理的检出目录位于 `lazy.nvim` 数据目录之外，在验证检出目录的 `HEAD` 与声明的固定 `commit` 一致后，通过经验证的本地 `dir` 加载其客户端。

独立客户端使用仓库根目录。单体仓库客户端使用相对 `subdir`，例如 `clients/nvim`。在暂存区验证规范化路径。拒绝路径穿越、逃出检出目录，以及逃出选定客户端子树的符号链接，包括指向同一检出目录下同级路径的链接。保留客户端运行时内容，并验证经 `dir` 加载时 `plugin/`、`after/` 和帮助标签可用。

### REQ-FE-02

在显式激活时使用已解析的后端启动前端或终端工具，并为探测子进程设置超时。启动和 `:checkhealth azalea` 启动 0 个守护进程。仅被动报告后端缺失、不兼容或超时。认证和领域逻辑由外部工具负责。凭据和工具可写状态不进入编辑器核心、插件锁文件或共享诊断信息。

<a name="operations"></a>

## 9. 运行策略与验证

### REQ-OPS-01

设置 `mouse = ""` 并保持 `unnamedplus` 未设置，以支持纯键盘 SSH 操作。OSC 52 默认仅复制。普通 `yy` 和 `p` 使用内部寄存器。显式 `"+y` 发送 OSC 52 复制，并缓存当前会话的文本与寄存器类型。显式 `"+p` 读取缓存且不查询远端剪贴板。可通过终端自身的粘贴操作读取外部剪贴板。仅设置 `features.osc52_bidirectional = true` 时允许 OSC 52 查询。

通过 PTY 捕获复制字节并验证默认不发送查询。记录直接 SSH 和 tmux 的设置，包括适用的 terminfo、`Ms`、`set-clipboard` 或 `allow-passthrough`。

### REQ-OPS-02

大文件模式的可调阈值默认是 **1 MiB 或 25,000 行**，读入前检查大小，读入后检查行数。保留可用的文件类型、高亮、折叠和语义标记。延后辅助 blame、空闲检查、内嵌提示、自动预览、重复符号刷新及装饰性重绘。动画默认关闭。用 `:AzaleaPlainRead [file]` 以只读、无高亮模式查看文件。仅在确定要放弃未保存的修改时使用 `:AzaleaPlainRead!`。用 `:edit` 恢复正常阅读。

有已验证的 C/C++ 解析器时，对达到 **100,000 行或 8 MiB** 的大文件延后 Tree-sitter 高亮和表达式折叠。使用原生语法高亮和默认展开的缩进折叠。语法同步最多回看 300 行，远距离跳转后，超长多行注释的高亮可能不完整。文本对象和大纲仍可按需使用。`<leader>cz` 按需解析，只收起与缩进折叠匹配的函数体。状态栏显示进度。扫描期间再次按键、修改文件或切换窗口时取消本次折叠，保留其他窗口及原有折叠。

使用最近的上级 `.git` 标记确定仓库 cwd，支持链接工作树。在仓库外使用包含当前缓冲区的最深已附加 LSP 工作区，其次使用窗口局部 cwd。用 `:AzaleaRoot` 查看选定的根目录。语言服务端工作区、编译数据库和格式化配置发现遵循各自的项目规则。

### REQ-OPS-03

| 验证层级 | 所需证据 |
| --- | --- |
| 离线无头 | 在 Neovim `0.12.0`、`0.12.6` 和 `0.13.0` 的隔离环境中测试断网启动、安装备份与恢复、插件锁定 SHA 与加载、解析器与查询运行、UI 和目录边界。从调用 `:checkhealth azalea` 到读取完整报告的总时限为 5,000 ms，包括异步渲染。 |
| PTY / OSC 52 | 验证直接 SSH 和 tmux 场景中的纯键盘操作、复制字节、会话缓存粘贴及查询行为。 |
| 实际 LSP / 外部前端 | 在代表性项目和已验证平台上运行真实服务端、格式化程序及显式激活的外部工具。单独记录需要身份验证的场景。 |

按层级报告命令、版本以及通过、失败或不可用的结果。在 `v1.0` 前根据已记录的基准校准启动和 SSH 字节预算。
