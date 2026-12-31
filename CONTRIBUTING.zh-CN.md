<a name="contributing"></a>

# azalea.nvim 贡献指南

[English](CONTRIBUTING.md) · **简体中文** · [返回 README](README.zh-CN.md)

<a name="contributing-hooks"></a>

## 本地 Git 钩子

在仓库根目录启用钩子。每个克隆只需配置一次。

```sh
git config --local core.hooksPath .githooks
```

- `.githooks/pre-commit` 验证作者和提交者身份，运行 `git diff --cached --check`，并检查暂存新增与类型变更中的禁止路径和敏感信息（包含加密的 PKCS#8 私钥）。
- `.githooks/commit-msg` 校验严格 UTF-8 并检查 Conventional Commits 1.0 格式，标题最多 100 个 Unicode 字符，建议 72 个以内。`Merge `、`Revert `、`fixup! ` 和 `squash! ` 前缀通过 UTF-8 和 100 字符上限检查后可跳过格式检查。
- `.githooks/pre-push` 禁止所有分支上的非快进更新（强制推送），无条件禁止删除 `refs/heads/main` 和 `refs/heads/master`，并阻止直接推送到 `refs/heads/main` 和 `refs/heads/master`。仅维护者极少数初始化或发布维护可使用钩子覆盖项 `AZALEA_ALLOW_MAIN=1` 对 `main` 或 `master` 执行快进更新。

<a name="contributing-branches"></a>

## 主题分支与分支保护

在独立主题分支或该分支上的隔离 `git worktree` 开发。从 `origin/main` 创建分支，按变更内容命名，例如 `feat/installer-restore`、`fix/ssh-clipboard` 或 `docs/contributor-guide`。发起以 `main` 为目标的拉取请求。不要在 `main` 或 `master` 上直接开发或推送，禁止强制推送。

通过审查和 CI 后，采用 **Squash and merge** 或 **Rebase and merge**。合并后的提交标题应符合下文的提交规范。

保护 `main`，以及存在的 `master`。要求通过拉取请求合并、获得审查批准、通过 CI 并保持线性历史。禁止强制推送和删除分支，并对管理员应用同样规则。

<a name="contributing-identity"></a>

## 作者与提交者身份

将 `user.name` 和 `user.email` 设为你希望公开的身份。如需隐藏个人地址，使用仓库托管平台提供的隐私提交地址。钩子拒绝空白或占位身份、`root`，以及仅在主机本地有效或保留占位的地址（`@localhost`、`.localhost`、`.localdomain`、`.local`、`.invalid` 与 `@example.{com,org,net}`）。

在 `~/.gitconfig` 中使用 `includeIf`，将设置限定到你的检出目录。将示例路径替换为实际的克隆位置。

```gitconfig
[includeIf "gitdir:~/src/azalea.nvim/"]
    path = ~/.gitconfig-azalea
```

在被包含的文件中设置身份及可选的 `azalea.allowedEmailPattern`，也可通过 `git config --local --edit` 为单个克隆设置。钩子对作者和提交者使用同一生效规则。

提交前检查生效的身份。可选用 SSH 或 GPG 为提交签名。

```sh
git var GIT_AUTHOR_IDENT
git var GIT_COMMITTER_IDENT
```

<a name="contributing-files"></a>

## 本地文件与凭据

- 本地覆盖不纳入 Git，包括 `lua/azalea/local.lua`、`azalea.local.*`、`*.local`、`*.local/`、`*.local.*` 和 `*.local.*/`。
- 临时文件和生成的状态保留在本地，包括 `.nvimlog`、`*.log`、`nvim-pack-lock.json`、`.acceptance/`、`azalea-backups/`、`.backups/`、`state/`、`cache/`、`*.shada`、`*.shada.tmp.*`、`Session.vim`、交换文件（`*.sw[a-p]`、`*~`）及安装备份（存放在仓库之外，默认 `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`）。将随附的 `lazy-lock.json` 纳入 Git。
- `.env`、密钥和凭据不纳入 Git。文档、测试夹具和共享诊断中的机器专用路径、私有仓库、主机名和身份应使用占位值。

钩子检查强制加入暂存区的路径，以及符号链接变成普通文件的类型变更。它扫描暂存新增内容中的私钥（包含加密 PKCS#8 私钥）、令牌、Webhook 和 URL 内的凭据。CI 优先扫描已跟踪文件树和拉取请求的提交区间（含合并提交相对各父提交的解决差异）。

提交前检查暂存区。

```sh
git status --short
git diff --cached --name-status
git diff --cached --check
git diff --cached
```

<a name="contributing-commits"></a>

## 提交信息规范

遵循 Conventional Commits 1.0，用简短的祈使句概括变更，作用域可省略。标题最多 100 个字符，建议 72 个以内。

```text
fix(ssh): restore clipboard forwarding
```

| 类型 | 用途 |
| --- | --- |
| `feat` | 新增功能。 |
| `fix` | 修复缺陷。 |
| `docs` | 修改文档。 |
| `refactor` | 在保持行为一致的前提下重构代码。 |
| `test` | 新增或修改测试。 |
| `perf` | 改善性能。 |
| `build` | 调整构建或依赖。 |
| `ci` | 调整持续集成。 |
| `chore` | 处理日常维护。 |
| `revert` | 撤销先前的变更。 |

建议作用域包括 `core`、`ssh`、`largefile`、`lsp`、`lang`、`plugins`、`install`、`ui`、`catalog`、`frontend`、`lock`、`docs`、`ci` 和 `repo`。每次提交包含一个逻辑变更。破坏性变更在标题冒号前加 `!`，或使用 `BREAKING CHANGE:` 脚注。

<a name="contributing-contracts"></a>

## 开发约定

将变更限定在[产品需求](docs/PRD.zh-CN.md)和[路线图](docs/ROADMAP.zh-CN.md)的范围内。

- 以原生 Neovim 为先，支持 **Neovim >= 0.12.0**，参考版本 **0.12.6**。使用独立的 `folke/lazy.nvim`，不继承第三方发行套件。设置 `install.missing = false` 和 `checker.enabled = false`，使日常启动的网络 I/O 为零。
- 验证 `install.sh` 的暂存及存放在仓库之外的带时间戳 XDG 备份与恢复。修改安装前探测 Neovim 可执行文件兼容性。将选定锁定仓库检出到固定提交（或针对一次性锁文件副本执行 `:Lazy restore`），按原始随附 `lazy-lock.json` 验证每个选定仓库的实际 `HEAD` SHA 和可加载性，允许未启用的 Tier-2 和 Tier-3 条目保持缺失。安装或更新期间严禁运行 `nvim --headless "+Lazy! sync" +qa`。[安装脚本约定](docs/PRD.zh-CN.md#installer-contract)
- 遵守[插件分层与单一职责约定](docs/PRD.zh-CN.md#local-configuration)。保持 `autoformat = false`，显式绑定可执行文件，保持全局 `PATH`，并默认关闭 Tier-2 和 Tier-3 功能。
- 遵循 [Base UI 约定](docs/PRD.zh-CN.md#base-ui)。原生控制台组件由 `poryatlas/devon.nvim` 提供，宿主配置位于精简的 `lua/azalea/ui/` 桥接层。使用 [Devon `v0.2.1` 的锁定提交](docs/V0.1_RELEASE.zh-CN.md#devon)，分别在独立环境和 Azalea 中运行同一控制台测试夹具。验证客户端直接加载 Devon，检查 `devon.api_level >= 1`，并通过 `devon.has(...)` 查询所需能力。[工具包设计](docs/UI_TOOLKIT_DESIGN.md)
- 使用锁定版 Devon 和[阅读快捷键](README.zh-CN.md#readme-reading)测试 `v0.3` 的树形导航。外部工具目录保持默认关闭并独立隔离。[前端约定](docs/PRD.zh-CN.md#external-tools)

<a name="contributing-verification"></a>

## 验证与双语文档

复验发布版本时，请核对对应的标签与锁文件摘要（[v0.1.0](docs/V0.1_RELEASE.zh-CN.md#release-record)、[v0.2.0](docs/V0.2_RELEASE.zh-CN.md#release-record)、[v0.3.0](docs/V0.3_RELEASE.zh-CN.md#release-record)），再按该版本的 [CI 工作流](.github/workflows/ci.yml)执行。在仓库根目录用 StyLua 2.1.0 执行 `stylua --check .`，保持两个空格缩进。对 `install.sh`、`tests/*.sh` 和 POSIX 钩子逐个执行 `sh -n`。仅运行单元测试无需插件镜像，需可用的 Neovim 和 Linux 网络命名空间。

```sh
unshare -rn true && sh tests/run.sh --unit
```

完整验证前，请将 `NVIM_0120`、`NVIM_0126`、`NVIM_0130` 分别设为 Neovim `0.12.0`（最低）、`0.12.6`（参考）和 `0.13.0`（兼容性验证）的绝对路径，导出 `AZALEA_PLUGIN_CACHE`，指向仓库外含 28 个 `<name>.git` 裸镜像的绝对路径。安装脚本也读取此变量。若需联网准备镜像，可指定一个尚不存在且父目录已存在的缓存目录，单独执行 `"$NVIM_0120" --headless -u NONE -i NONE --noplugin -l tests/prepare.lua`。测试使用独立的 `NVIM_APPNAME` 和临时 XDG 根目录，在断网环境中验证 `VimEnter` 后的行为。

另外将 `AZALEA_PARSER_CACHE` 导出为仓库外尚不存在的绝对目录，先联网运行 `"$NVIM_0120" --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua --prepare`。解析器需要 tar 和 C 编译器。真实项目测试需要 CMake、C/C++ 编译器、clangd 和 clang-format。请安装 ccls 和 ShellCheck 以覆盖额外场景。

升级回归使用 Neovim `0.12.6`。请确保本地 Git 历史包含 [v0.1.0](docs/V0.1_RELEASE.zh-CN.md#release-record) 和 [v0.2.0](docs/V0.2_RELEASE.zh-CN.md#release-record) 的发布提交。测试会离线导出两版安装器，检查回退，并确认从 Oil 切换到项目树后仍能使用 v0.2 的本地配置和双分屏会话。

```sh
(
  set -eu
  python3 tests/mirrors.py
  NVIM_BIN="$NVIM_0126" sh tests/upgrade.sh
  for bin in "$NVIM_0120" "$NVIM_0126" "$NVIM_0130"; do
    NVIM_BIN="$bin" sh tests/run.sh
    NVIM_BIN="$bin" sh tests/treesitter.sh
    NVIM_BIN="$bin" python3 tests/pty_osc52_spec.py
    NVIM_BIN="$bin" sh tests/smoke.sh startup project health
    NVIM_BIN="$bin" sh tests/timing.sh
    NVIM_BIN="$bin" unshare -rn -- sh tests/live.sh
  done
)
```

计时脚本测量首次打开项目树和文件预览的耗时，包含预览延迟。提供解析器缓存后，还会测量生成的 C++ 文件的 500 行精简大纲、1,000 行完整大纲、文件未修改时重开大纲，以及 100,000 行 C 文件的首次重绘和跳到末行。记录主机和负载。设置 `AZALEA_PARSER_CACHE` 后，PTY 测试在首行出现时立即发送 `G`，分别测量直连和 tmux 下到末行显示的耗时。真实语言服务测试会检查跨文件定义预览、引用分组和调用关系。请单独记录服务器不支持的调用方向。

在 40 列、12 行的终端内，在浮动大纲按 `p`，确认选中的源码行可见。快速切换预览、关闭并重新打开大纲，检查选中项，再按 `r` 刷新。在服务器返回前连按两次 `<Space>cp`，预期只发一次请求并进入预览。分别在等待期间按 `Esc` 或切换分屏，确认迟到的结果不会抢走焦点。

改动 UI 时，分别检查空白交互启动和 `nvim .`。确认首次按键能收起提示并正常执行原有操作。在没有图标字体的窄终端中检查 `<Space>?`、`Backspace`、`Esc` 和状态行。验证 `nvim .` 打开项目树，未启用 `features.oil` 时 `-` 保留原生移动。另请检查浅色配色方案与 `background` 不一致时的显示、256 色终端中的状态行是否使用显式背景且未继承反显（例如使用 `default` 配色方案），以及过长的 Git 分支名是否会截短以留出文件名的显示空间。在真彩色和 256 色终端中检查六种模式颜色，包括 `background` 与实际配色不一致的情况。验证 ASCII 状态行标签、四种可选字形样式、窄窗口回退，以及两种 `ambiwidth` 设置下的欢迎页布局。调整窗口大小，依次检查大屏、标准、紧凑和隐藏布局，再确认首次按键正常执行且欢迎页不会重新出现。

分别在分屏中有未保存文件和存在隐藏草稿时按 `<Space>sl`。确认窗口和选项保持不变，保存后重试。在 `K` 打开的悬浮窗获得焦点前后，分别按 `Esc` 验证关闭行为。切换文件时检查 `[Large]` 标记，在 Oil 中改名后检查相对路径。

启用自动会话后，分别直接打开单个和多个文件，确认快照不变。验证两种存档先后顺序和恢复被阻止的情形。让两份草稿同时发生冲突，在 `<Space>fc` 里用 `j/k` 浏览，关闭 Diff 并取消重载。检查两份草稿和磁盘文件。按字面量搜索 `array[index]`，限定目录和文件名后按 `Alt-x`。确认命中路径一致、文件未改写、Quickfix 历史保留。再用两行选区重复操作，确认换行和缩进都保留。

验证跨项目切换时，先保存第一个项目的两处分屏，再带文件参数启动另一个项目。用 `<Space>fp` 和 `s` 恢复第一个项目。保存、重启后检查 `:ls` 和 `:args` 是否混入其他文件或目录。将终端缩至 40 列，确认可以按缓冲区编号区分两个同名冲突文件。

联网或需要后端认证的测试须显式启用。在拉取请求里记录命令、版本以及通过、失败或不可用的结果。说明检查或版本不可用的原因。

| 验证层级 | 覆盖范围 |
| --- | --- |
| 离线无头 | 冒烟与契约检查，包含暂存安装与恢复、锁定插件加载、导航和 Base UI。所有版本均须在 5,000 ms 总时限内等到完整的健康报告。 |
| PTY / OSC 52 | 通过直连和 tmux 检查复制字节、缓存粘贴、零读取查询、窗口缩放，以及终端提示框输入、回调和焦点恢复。另行记录真实 SSH 传输。 |
| 实际 LSP / 外部前端 | 记录真实 CMake 项目、clangd、ccls 和 clang-format 的结果。外部前端不在本里程碑范围内。 |

在同一变更中同步更新 `README`、`docs/PRD`、`docs/ROADMAP`、`CONTRIBUTING` 及其 `.zh-CN.md` 对应文档。保持章节顺序、稳定锚点、数字、插件名称和里程碑一致。检查全部相对链接和片段。使用 UTF-8，保留末尾换行，避免多余空白。使用通用示例和占位路径。

按 [SECURITY.md](SECURITY.md) 中的流程披露漏洞。

<a name="contributing-license"></a>

## 许可证

Copyright 2026 Pory Atlas。贡献采用 [MIT 许可证](LICENSE)。
