<h1 align="center" id="azaleanvim"><img src="assets/banner.webp" width="100%" alt="Azalea.nvim — 杜鹃花下，呆呆兽从石井里探出头来"></h1>
<p align="center">
  Azalea.nvim 让你在 SSH 会话中用 Neovim 跳转代码、查看 Git 变更。
</p>
<p align="center">
  <strong><a href="#readme-installation">安装</a></strong> · <a href="README.md">English</a> · 简体中文
</p>

<a name="readme-installation"></a>

## 安装与恢复

在 Linux x86-64 上，请准备 Neovim `>= 0.12.0`、Git `>= 2.17`、`flock`、GNU coreutils、`find`、`awk`、`rg`、`fd` 和 `fzf >= 0.36.0`。在 Neovim 配置和插件目录之外运行以下命令。示例使用独立的应用名 `azalea-v02`，保留默认的 `nvim` 配置和用 `azalea` 安装的 [`v0.1.0`](docs/V0.1_RELEASE.zh-CN.md#release-record)。安装时默认从 GitHub 获取插件，离线安装可指定[本地镜像](CONTRIBUTING.zh-CN.md#contributing-verification)。

如需原地升级复制安装的旧版，请先关闭旧版实例，将下方命令中的 `azalea-v02` 统一替换为原应用名。安装脚本会备份即将替换的配置和插件。请保留安装时打印的恢复命令，详见[升级与回退](docs/V0.2_RELEASE.zh-CN.md#upgrade)。

```sh
git clone --branch v0.2.0 --single-branch https://github.com/poryatlas/azalea.nvim.git azalea.nvim-v0.2.0 &&
  cd ./azalea.nvim-v0.2.0 &&
  export NVIM_APPNAME=azalea-v02 &&
  sh install.sh --check &&
  sh install.sh --install &&
  nvim .
```

Neovim 会用 Oil 打开刚克隆的仓库目录。在新终端中运行 `NVIM_APPNAME=azalea-v02 nvim .` 可浏览当前目录。在 Neovim 中运行 `:checkhealth azalea`。按 `<Space>?` 查看键位，按 `<Space>ff` 查找文件，按 `<Space>fg` 搜索文本。

| 调用 | 行为 |
| --- | --- |
| `sh install.sh --check` | 探测可执行文件和所需绑定，不改动现有安装。 |
| `sh install.sh --install` | 默认安装副本。重装时保留已安装副本的 `lua/azalea/local.lua`，排除源码目录中的私有配置。 |
| `sh install.sh --install --symlink` | 将配置链接到当前检出目录并使用其中的本地配置。可先运行 `sh install.sh --check --symlink`。 |
| `sh install.sh --restore <id>` | 使用安装结束时打印的恢复命令，在相同的备份根目录下按 ID 恢复配置和插件。 |

`v0.2` 安装脚本按只读的 `lazy-lock.json` 在暂存区验证 16 个 Core 仓库和已选 Tier-2 仓库的 `HEAD` SHA 和可加载性，再将受影响的 XDG 配置和插件目录备份到仓库之外，默认位于 `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`。安装和恢复均保留现有状态与缓存。日常启动不联网（`install.missing = false`、`checker.enabled = false`）。安装或更新期间严禁执行 `nvim --headless "+Lazy! sync" +qa`。见[安装脚本约定](docs/PRD.zh-CN.md#installer-contract)。

<a name="readme-design"></a>

## 项目设计

Azalea.nvim [`v0.2.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.2.0) 面向 Linux x86-64，新增 C/C++ 智能编辑、Git 工作流和可选插件。详见[发布说明与验收结果](docs/V0.2_RELEASE.zh-CN.md)。

1. **`v0.2` 编辑器。** 基于 Neovim 0.12+ 和独立的 `folke/lazy.nvim`，不继承第三方发行套件。默认采用 `mouse = ""`、SSH 下仅复制的 OSC 52 和 `autoformat = false`，支持大文件阅读。工具绑定保留全局 `PATH`，`:checkhealth azalea` 在限定时间内检查依赖，不启动守护进程。
2. **阅读与编辑。** [当前开发版](#readme-reading)在 C/C++ 和 Git 工作流基础上加入键盘导航、按需预览和项目搜索。

<a name="readme-platforms"></a>

## Neovim 与平台支持

API 最低要求为 **Neovim >= 0.12.0**，参考版本为 **0.12.6**。也可选用 **0.13.0**，CI 已覆盖该版本的兼容性测试。官方 Linux x86-64 预编译 Neovim 要求 `GLIBC_2.34`。优先探测已选定的 Neovim 可执行文件；若预编译二进制无法在旧版 glibc Linux 服务器（例如 glibc 2.32）上运行，再从源码构建受支持的 Neovim 版本并重新运行 `sh install.sh --check`。`lazy.nvim` 默认的部分克隆路径要求 Git >= 2.19，因此 `install.sh` 在旧版 Git 主机上使用兼容的检出路径。

官方 `tree-sitter-cli` 二进制可能要求 `GLIBC_2.35`–`GLIBC_2.39`，官方 Neovim 不附带 C++ 解析器。单独构建或暂存兼容的解析器和查询，使日常编辑无需 `tree-sitter-cli`。见[工具链需求](docs/PRD.zh-CN.md#toolchains)。

<a name="readme-editor"></a>

## C/C++ 和 Git

安装 `v0.2` 后保持相同的 `NVIM_APPNAME` 和 XDG 环境，在仓库根目录单独运行以下命令。构建需要 Git、tar 和 C 编译器（默认 `cc`）。默认获取锁定的语法源码，也可以使用[离线缓存](specs/002-v02-editor/quickstart.md)。

```sh
nvim --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua
```

重启后，C 和 C++ 使用通过 ABI 与查询校验的解析器。用 `af`/`if`、`ac`/`ic`、`aa`/`ia` 选择函数、类和参数，保留原生可视模式 `an`/`in`。更新查询锁后重新构建。构建失败会保留上一代，安装脚本的恢复操作不改动解析器。

准备 `clangd`、`clang-format` 和项目的 `compile_commands.json`。输入时由 Blink 提供补全。用 `<C-n>` 和 `<C-p>` 选择，`<C-y>` 接受，`<C-e>` 取消。按 `<Space>cf` 根据当前文件的 `.clang-format` 显式格式化。默认保存不格式化。缺少工具时运行 `:checkhealth azalea` 检查绑定。用 `:echo stdpath('config')` 找到配置目录，在其 `lua/azalea/local.lua` 中指定源码树外的构建目录和需要的可选功能。

```lua
return {
  features = { quicker = true, friendly_snippets = true },
  toolchains = { clang_format = "/usr/bin/clang-format" },
  projects = {
    ["~/src/example"] = {
      cpp_lsp = {
        server = "clangd",
        cmd = "/usr/bin/clangd",
        args = { "--compile-commands-dir=/path/to/build" },
      },
    },
  },
}
```

若使用 ccls，将项目的 `cpp_lsp` 换为 `{ server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } }`。启用新仓库后，用原安装模式重新运行 `sh install.sh --install`（链接安装加 `--symlink`），再重启。上例启用了增强的快速修复列表和含 `#guard` 的补全片段。[全部开关及手动依赖](docs/PRD.zh-CN.md#tier-2)

用 `]c` 和 `[c` 跳转变更块，按 `<Space>hp` 预览（`Esc` 关闭）、`<Space>hs` 暂存、`<Space>hr` 重置、`<Space>hb` 查看行归属。大文件和纯文本阅读停用变更标记。使用 `:Git` 查看状态、`:Gclog` 查历史、`:Gdiffsplit HEAD` 打开原生差异视图，或用 `:Git difftool --name-status` 列出变化。

<a name="readme-reading"></a>

## 在 v0.3 开发版中阅读代码

上方安装示例使用已发布的 `v0.2.0`。在当前开发版中，`nvim .` 打开只读 Devon 项目树。`l` 展开，`h` 收起，`Enter` 打开，`q` 关闭。按 `P` 固定项目树或大纲，`Tab` 在两者间切换。项目会话不保存侧栏。

| 用途 | 按键 |
| --- | --- |
| 浏览文件和符号 | `<Space>e` 打开项目树，`<Space>co` 打开大纲，`<Space>fs` 搜索符号。 |
| 阅读 C/C++ | `<Space>ch` 切换头文件和源文件。装好 C/C++ 解析器后，`<Space>cz` 收起函数体或恢复原来的折叠。 |
| 追踪调用 | `<Space>ci` 查调用者，`<Space>cu` 查被调用者，`<Space>cl` 恢复最近的调用树。逐层展开感兴趣的分支。 |
| 跳转或预览 | `gd` 优先用 LSP 查定义，`<Space>cm` 查实现。唯一结果直接跳转，多处命中时列出候选。`<Space>cp` 原地预览定义，等待服务器响应时可再按一次，结果返回后直接进入预览。`Esc` 取消请求或关闭预览。 |
| 查看引用 | `<Space>cr` 按文件分组，即使只有一处引用也显示列表。用 `p` 开关预览。在引用或实现列表中，`Alt-q` 把单条位置或整个文件组导出到新的 Quickfix 列表，`:colder` 回到上一份。 |
| 找回阅读位置 | `<Space>fj` 搜索跳转记录，`<Space>fm` 查标记，`<Space>fo` 查最近文件。保留原生 `Ctrl-O` 和 `Ctrl-I`。 |
| 项目搜索 | `<Space>fg` 输入正则。选中后按 `<Space>fg` 或普通模式按 `<Space>fw` 按原文搜索。项目树中用 `g/` 搜索指定目录。`<Space>fh` 恢复本次运行中每个项目最近 30 条搜索。 |
| 预览替换 | `Alt-x` 将查询词、匹配方式、目录和过滤条件带入 Grug Far，进入预览不写文件。`<Space>fr` 或 `<Space>sr` 打开全新预览。 |
| 重访项目 | `<Space>fp` 打开最近项目。`f` 筛选，`Enter` 打开项目树，`s` 恢复最近保存的会话，`d` 只移除历史记录。 |
| 查看磁盘变化 | `<Space>fc` 或 `:AzaleaChanges` 优先列出未解决冲突。同名文件可用缓冲区编号对照 `:ls`。`d` 打开原生 Diff，在磁盘一侧按 `q` 返回。`K` 保留草稿且不写盘，`r` 确认后重载。若读取期间磁盘版本再次变化，草稿会以只读方式保留，方便重新核对。`q` 关闭列表并保留待处理项。 |
| 查快捷键 | `<Space>?` 查看分组，`<Space>fk` 搜索说明。 |

大纲中按 `a` 切换精简和完整模式，浮窗中按 `p` 预览源码，按 `r` 刷新。文件未修改时，重开大纲可以复用上一次 Tree-sitter 结果。如果 C++ 头文件大纲不全，可用 `:set filetype?` 检查。若 `.h` 被识别为 C，用 `:setlocal filetype=cpp` 后重新打开大纲。设置 `navigation.gd = "native"` 可保留 Vim 的 `gd`，改用 `<Space>cd` 跳转到 LSP 定义。

已配置解析器时，标记为 `[Large]` 且达到 100,000 行或 8 MiB 的 C/C++ 文件默认用原生语法高亮和缩进折叠，打开即可编辑。按 `<Space>cz` 后可继续浏览，扫描完成后会收起符合缩进层级的函数体。扫描期间再按一次可取消。部分函数体没有收起时，可用 `:setlocal shiftwidth?` 检查缩进宽度。只想快速查看时可用 `:AzaleaPlainRead file`。

项目搜索中用 `Alt-d` 切换目录，`Alt-t` 输入 `*.cpp *.hpp` 等文件名模式，`Alt-h` 包含隐藏文件，`Alt-i` 包含被忽略的文件，`Alt-f` 跟随符号链接。`Alt-r` 切换正则与字面量，`Alt-q` 将选中结果导出到 Quickfix。恢复历史时会带回这些设置，新搜索沿用项目默认范围。

自动保存和自动恢复分别开启，默认均关闭。直接打开一个或多个文件时，除非主动恢复会话，否则退出时保留项目原快照。无参数交互启动可自动恢复最近保存的会话。`<Space>sl` 始终加载手动存档。

在[本地配置](docs/PRD.zh-CN.md#local-configuration)中设置 `features.oil = true` 后，可用 `-` 进入 Oil 编辑目录。未启用时保留 Vim 原生移动。现有插件锁文件保持不变。

<a name="readme-ui"></a>

## 工具控制界面的 Base UI

不带文件或目录参数启动 `nvim` 时，欢迎页居中显示 Azalea 字标、花树与石井图案以及快捷键提示。首次按键收起欢迎页并执行原有操作。图案使用标准 Unicode，必要时回退到 ASCII。默认状态行标签无需图标字体。状态行优先显示文件名和状态标记，截短过长的 Git 分支名，并适应窄窗口。设置 `icon_style = "glyph"` 后，可通过 `statusline.style` 选择 `powerline`（默认）、`slant`、`bubbles` 或 `blocks`。

- 按 `<Space>?` 查看按用途分组的项目快捷键，按 `Backspace` 逐级返回，按 `Esc` 关闭。用 `:WhichKey` 查看完整键位表。
- 用 `<Space>ss` 保存项目会话，用 `<Space>sl` 恢复。若有未保存的修改，Azalea 会提示对应的缓冲区并保留当前布局。保存修改后再试即可。
- 在符号上按 `K` 查看 LSP 文档，按 `Esc` 关闭。状态行显示 `[Large]` 时，大文件模式会减少后台处理，仍可正常编辑。
- 按 `<Space>tt` 打开共享终端。要收起窗口并保留正在运行的 shell，依次按 `Ctrl-\` 和 `Ctrl-N` 退出终端输入模式，再按 `<Space>tt`。

Azalea 锁定了 [`poryatlas/devon.nvim` `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1)。在终端输入模式下打开提示框并立即输入时，该版本会保留首字符。Devon 提供原生布局、树、多语言表格、流式日志、实时筛选和默认选中取消的确认框。Azalea 通过精简的 `lua/azalea/ui/` 桥接层配置 Devon 一次，注册 Core 的 `mini.input` 与 `fzf-lua` 全局交互，并在 `mini.statusline` 中显示 Devon 的单行进度。独立客户端直接使用 `require("devon")`，在 Azalea 中运行时自动沿用宿主样式和进度集成。见 [Base UI 约定](docs/PRD.zh-CN.md#base-ui)与[工具包设计](docs/UI_TOOLKIT_DESIGN.md)。

<a name="readme-plugins"></a>

## 插件分层与本地设置

| 层级 | 独立 Git 仓库数 | 默认状态 |
| --- | --- | --- |
| [Core](docs/PRD.zh-CN.md#tier-1) | 16 | 默认安装。`v0.1` 的 9 个锁定版本保持不变，`v0.2` 新增 7 个。 |
| [正式支持的可选模块](docs/PRD.zh-CN.md#tier-2) | 12 | 关闭。另有 4 个同仓 `mini.nvim` 模块可按需启用。 |
| [外部工具目录](docs/PRD.zh-CN.md#tier-3) | 4 | 关闭。原生终端 TUI 和单体仓库打包方式新增 0 个仓库。 |

现有矩阵共包含 **32 个独立 Git 插件仓库**。当前锁定 28 个仓库。Tier-2 按需安装，Tier-3 不纳入本轮 v0.3。Neovim 内置功能、同仓模块、Tree-sitter 解析器产物和外部 CLI 单独记录。在 Git 忽略的 `lua/azalea/local.lua` 中设置浏览、补全、快捷键提示、会话和工具链选项。见[本地配置结构](docs/PRD.zh-CN.md#local-configuration)。

<a name="readme-roadmap"></a>

## 发布里程碑

| 版本 | 重点 |
| --- | --- |
| [v0.1](docs/ROADMAP.zh-CN.md#v01) | 安装脚本、锁定插件、原生编辑器、Base UI、核心编辑与导航、健康检查和 CI。 |
| [v0.2](docs/ROADMAP.zh-CN.md#v02) | C/C++ 智能编辑、独立解析器生命周期、Git 工作流和 Tier-2 模块。 |
| [v0.3](docs/ROADMAP.zh-CN.md#v03) | 键盘导航、轻量项目浏览、代码阅读和编辑反馈。 |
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

代码采用 [MIT 许可证](LICENSE)。Copyright 2026 Pory Atlas。

<img src="assets/icon.png" width="48" height="48" align="left" alt="呆呆兽之井和井边的斜梯">

`poryatlas/azalea.nvim` 得名于城都地区的桧皮镇（Azalea Town）。横幅和图标都描绘了镇上的呆呆兽之井。

横幅由 [Pory Atlas 的 PNG 原图](https://github.com/poryatlas/poryatlas/blob/fd65c8c0832ef86fd9b7f7397616969817ee696d/assets/banners/azalea.png)压缩为 WebP，保留了完整画面和 2172 × 724 的分辨率。图标由[标准稿（SVG）](https://github.com/poryatlas/poryatlas/blob/faef3e520bc75c57fa13937e981eac817a015389/assets/azalea.svg)导出为 1024 × 1024 PNG，在 48 px 下仍能清楚分辨井沿和斜梯。

两幅图都是 [Pory Atlas 的宝可梦同人作品](https://github.com/poryatlas/poryatlas/blob/fd65c8c0832ef86fd9b7f7397616969817ee696d/docs/ARTWORK.zh-CN.md#素材记录)，不代表获得官方授权。MIT 许可证不涵盖第三方角色。
