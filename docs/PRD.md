**English** · [简体中文](PRD.zh-CN.md) · [Back to README](../README.md) · [Roadmap](ROADMAP.md)

<a name="prd"></a>

# Azalea.nvim Product Requirements

<a name="product-scope"></a>

## 1. Product Scope and Status

`poryatlas/azalea.nvim` takes its name from Azalea Town in Johto. The [icon](../assets/icon.png) depicts Slowpoke Well. See the [artwork credits](../README.md#readme-license). The code is licensed under the [MIT License](../LICENSE). Copyright 2026 Pory Atlas.

Azalea [`v0.1.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.1.0) includes the reversible installer, native editor, 9 locked Core repositories, Base UI and `:checkhealth azalea`. Azalea [`v0.2.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.2.0) adds C/C++, Git and all Tier-2 options, bringing the Core count to 16. Azalea [`v0.3.0`](V0.3_RELEASE.md) adds a read-only project tree, code navigation and project sessions with separate manual and automatic snapshots.

1. **Native-first Neovim configuration.** Build from scratch on Neovim 0.12+ and standalone `folke/lazy.nvim`, with zero inheritance from third-party distributions. Prioritize C/C++ in a multi-language editor with keyboard-only SSH, explicit formatting and toolchain bindings, responsive large-file reading, and a thin Base UI host bridge in `lua/azalea/ui/`.
2. **Project navigation.** Open files through a Devon tree or search with fzf-lua. Follow calls and references on demand. Reuse native jumps and marks. Keep tool bindings explicit and avoid background scans.

<a name="native-editor"></a>

## 2. Platform and Native Editor

### REQ-CORE-01

The API floor is **Neovim >= 0.12.0** and the reference version is **0.12.6**. Keep **0.13.0** as a tested upgrade option. Advance the reference when the curated plugins jointly support the new version. Official Linux x86-64 prebuilt Neovim requires `GLIBC_2.34`. Probe the selected Neovim executable first; if the probe fails on an older-glibc Linux server (e.g., glibc 2.32), document and support building a supported Neovim version from source. Note that `lazy.nvim`'s default partial-clone path requires Git >= 2.19, so `install.sh` uses a compatible Git checkout path on older Git hosts.

| Native capability | Default or explicit action |
| --- | --- |
| Editing | `gc` and `gcc` for comments, Visual `an` and `in` for incremental AST selection, uppercase marks `mA`–`mZ`, and persistent `undofile`. |
| LSP and lists | Native `vim.lsp.config`, `vim.lsp.enable`, `vim.diagnostic`, quickfix, and location lists. |
| Undo | `<leader>uu` loads `:packadd nvim.undotree` on demand. Restrict it to ordinary modifiable buffers with `readonly` off because Undotree cursor motion mutates undo state even with `readonly` set. |
| Diff | Native diff uses `inline:char,linematch:40`. Document `:packadd nvim.difftool` and recommend a dedicated tab. |
| External changes | Coalesce conflict notifications. Open `<leader>fc` on request. Keep pending drafts separate from the last 100 resolved events in memory. Read the whole disk file for comparison only on an explicit native diff. Before reloading, ask with Cancel selected and check both versions again. Restore the draft if the read fails. If a different version was read, protect it from a subsequent plain `:write` by marking the draft read-only. |
| Code locations | Jump to a unique definition or implementation. Preview in place with `<leader>cp`. A second press focuses the result of the same request. Cancel on `Esc` or leaving the source during lookup. Keep references in a list and calls in a tree. Export selected search results, references or implementations to Quickfix only on `Alt-q`. |
| C/C++ counterparts | `<leader>ch` asks clangd first. For a local fallback, check siblings and mirrored `src/` and `include/` paths. If neither works, accept a single package directory under `include/` when a matching include appears in the first 8 KiB of the source. Avoid recursive scans. |
| Session and terminal | Use `<leader>ss` to save a project session with `:mksession` and `<leader>sl` to load it. Check for unsaved changes, including hidden and unnamed buffers, before running the session script. If any are found, identify the buffer and keep the layout, cursor and options intact. Use `<leader>fp` to open a project or restore its latest session with the same draft check. After switching projects, unlist hidden, unmodified files outside the new project without unloading them. Preserve visible splits and mixed-project arguments. Store up to 30 roots in `stdpath("state")/azalea/recent.json`. Toggle one shared `:terminal` split with `<leader>tt`. |
| Terminal UI | Keyboard-only SSH and copy-only OSC 52 by default. Provide the large-file reading tier. Keep experimental `vim._core.ui2` off. |

<a name="installer-contract"></a>

## 3. Installer and Plugin Lock

### REQ-INSTALL-01

`install.sh` is a lightweight POSIX shell entry point. Each operation reports its result and the next actionable diagnostic when it fails.

| Invocation | Contract |
| --- | --- |
| `sh install.sh --check` | Run a read-only probe of the selected Neovim executable, version, Git version, platform, and required tool bindings. Report missing or incompatible inputs and recommend the source-build or older-Git path when a probe fails. |
| `sh install.sh --install` | Stage and verify the configuration and locked plugins, then publish a copy by default. Back up the affected managed XDG config and plugin data destinations (`$XDG_CONFIG_HOME/$NVIM_APPNAME` and `$XDG_DATA_HOME/$NVIM_APPNAME/lazy/<name>`) under a timestamped restore ID outside the repository checkout (default `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`) before replacing them, leaving live XDG state (`undo/`, `shada/`, sessions) and cache untouched. |
| `sh install.sh --install --symlink` | Use the same verification and backup procedure and link the configuration to the selected checkout. |
| `sh install.sh --restore <id>` | Validate the backup record and restore the recorded managed XDG config and plugin data destinations to their prior state while preserving live XDG state and cache. |
| `sh install.sh --tools <id>` | Reserved proposal outside v0.3. This checkout does not provide this command. |

For a symlink install, run `sh install.sh --check --symlink` first to validate the checkout profile. For offline installation, pass `--plugin-cache <dir>` with bare mirrors for 16 Core repositories and any selected Tier-2 repositories. [Full validation](../CONTRIBUTING.md#contributing-verification) uses all 28 mirrors.

Resolve the effective XDG paths, such as `~/.config/nvim` for the default config location. Stage and verify with isolated XDG roots. Store timestamped backups outside the repository checkout (default `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`). Record whether each affected path was absent, a directory, a regular file, or a symlink (including a dangling link) so restore can recover the prior layout, including removing paths the installation created. Validate all restore destinations and preserve unrelated XDG entries. A staging or verification failure leaves the current installation intact. A failed publication must leave the timestamped backup available for recovery.

Staging preserves the target `NVIM_APPNAME` inside isolated XDG directories so app-specific options select the same plugins as an ordinary launch. The installer checks each selected repository and commit. A plugin setup error or a change to the selection during verification stops installation before publication.

### REQ-INSTALL-02

Ship `lazy-lock.json` in Git with complete plugin commit SHAs, including the revision used to bootstrap standalone `folke/lazy.nvim`. Because upstream `:Lazy restore` only updates already-installed repositories and writes its configured lockfile, fresh installations populate the selected repositories by cloning and checking out each pinned commit from the shipped lock (using a checkout path that works without Git >= 2.19 partial clones). When invoking `:Lazy restore` over already-populated checkouts, point `lazy.nvim` at a disposable copy of the lockfile so the shipped `lazy-lock.json` stays strictly read-only. Compare every selected repository's actual `HEAD` SHA against the original shipped `lazy-lock.json` and verify loadability in staging; unselected Tier-2 and Tier-3 entries may remain absent. A missing or mismatched selected checkout, failed fetch, or unloadable selected plugin fails provisioning. Update `lazy-lock.json` deliberately as part of a reviewed plugin upgrade.

Never invoke `nvim --headless "+Lazy! sync" +qa` during installation or updates. That command can delete legacy directories, advance beyond the shipped revisions, rewrite `lazy-lock.json`, and exit 0 after a failed Git fetch. Require revision and loadability evidence from the staged configuration before publication.

Set `install.missing = false` and `checker.enabled = false` in `lazy.nvim`. Ordinary startup loads provisioned packages with zero network I/O. Track parser artifacts and external executable compatibility separately from the Git plugin lock.

<a name="base-ui"></a>

## 4. Base UI for External-Tool Controls

### REQ-UI-01

| Component | Responsibility |
| --- | --- |
| `poryatlas/devon.nvim` windows and actions | [Devon `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1) requires Neovim `>= 0.12.0` and has no third-party runtime dependencies. It owns native `popup`, `split`, responsive `layout`, and action-driven `help`. Buffer-local `g?` opens help in console buffers and preserves native reverse search `?`. |
| Devon data views and controls | `tree` preserves expansion and selection by stable backend ID. `table` uses stable row IDs, display-cell layout, and UTF-8 byte-range extmarks. `log` batches bounded streaming output and preserves the reader's viewport. Native buffers support `/` search, internal `yy`, and explicit `"+y` OSC 52 copying. `devon.yank` copies raw values on explicit action. `prompt` uses `filetype = "devon_prompt"`, dispatches filter changes outside textlock (`E565`), and reads the current buffer on submit to preserve fast input. `confirm` preselects Cancel. Both return a handle synchronously. A prompt opened from Terminal mode (`t`) accepts continuous typing in Insert mode (`i`). Submit and Escape each complete once and return to the original terminal window and buffer in Terminal-Normal mode (`nt`). Calling `handle:cancel()` delivers `done(nil)` for a prompt or `done(false)` for a confirmation exactly once. |
| Global `vim.ui.input` and `vim.ui.select` | Use Core `mini.input` for the global floating `vim.ui.input` prompt (waiting for user submission while keeping editor events and background subprocess log streaming responsive). Register Core `fzf-lua` with `{ no_hide = true }` so Escape delivers `(nil, nil)` exactly once. Both adapters add zero repositories. |
| Notifications and progress | Devon delegates one-shot messages to the configured notification renderer and tracks concurrent keyed progress. The most recently updated item appears in a single `mini.statusline` segment with a count of other active items. The segment displays LSP and tool-action progress and escapes literal `%`. `mini.statusline.section_lsp()` reports only the attached client count. Opt-in `mini.notify` is compact and borderless with `lsp_progress.enable = false` to avoid token collisions across same-name clients. |

On narrow screens, simplify the statusline while keeping Oil, Aerial, the Git index and the shared terminal easy to identify. Reserve one sign column in regular files so diagnostics and Git signs do not shift the text. Use high contrast for the selected completion item with Catppuccin. Use upright standard Unicode artwork for the flowering tree, Azalea wordmark, and stone well, with a display-width-safe ASCII fallback and transparent welcome backgrounds. In RGB and 256-color terminals, derive three levels of statusline surfaces and readable semantic badges, including mode colors, from the active colorscheme even when `background` differs from the palette. Set explicit statusline backgrounds without inherited reverse video. Keep the background continuous for flat and connected styles (`powerline`, `slant`, `blocks`). Use intentional canvas gaps for `bubbles`. Give the filename and status flags priority over secondary metadata such as long Git branch names and symbol context.

Show `[Large]` in large-file mode independently of the read-only flag. For files under the window's working directory, use relative paths even after an Oil rename, or just the filename in narrow splits. Let `Esc` close LSP hover documentation from the source window or the hover itself without replacing user mappings.

Leave global `vim.o.winborder` unset at `""`. The locked `folke/lazy.nvim` `v11.17.5` `lazy_backdrop` inherits the global option, and a non-empty border shrinks its backdrop frame. The empty default also preserves the `NuiLayout` containers used by optional Tier-3 `leetcode.nvim`. Devon specifies a border on every float. Azalea sets `"rounded"` individually for visible Devon floats, `mini.input`, Blink, diagnostic floats and Git hunk previews. Devon uses `"none"` for structural containers and as a fallback on tiny screens. [Toolkit design](UI_TOOLKIT_DESIGN.md)

### REQ-UI-02

Expose the host bridge through `lua/azalea/ui/init.lua` and keep the theme configuration in `lua/azalea/ui/theme.lua`.

The [pinned Devon release](V0.1_RELEASE.md#devon) exposes API level 2. Host setup and `:checkhealth azalea` share one compatibility check. Require `devon.api_level >= 1` and query `devon.has(...)` for `layout`, `tree`, `table`, `log`, `prompt`, `confirm`, `actions`, `status`, and `buf`. The feature keys for `devon.help` and `devon.yank` are `actions` and `buf`, respectively. Clients calling `popup` or `split` directly also check `win`.

| Interface | Contract |
| --- | --- |
| `ui.setup(opts?)` | Idempotent host setup. After the compatibility check passes, call `require("devon").setup({ border = "rounded", help_key = "g?", icons = ..., highlights = ..., on_status_change = ... })` once. The callback redraws `mini.statusline`. `register_ui_input` and `register_ui_select` both default to `true` and control registration of the Core global adapters. |
| `ui.theme` | Supplies `Devon*` semantic highlight links for `catppuccin-mocha` with a readable native `default` fallback. Map the host's `icon_style` values `"ascii"` and `"glyph"` to Devon's `"ascii"` and `"nerd"` icon presets, respectively. |
| `ui.notify(text, level?, opts?)` | Delegates to `devon.notify(...)` for one-shot messages and keyed progress updates. |
| `ui.status(opts?)` | Delegates to `devon.status(opts)`. The `mini.statusline` segment passes `{ escape_statusline = true }`. |

Standalone packages under `clients/nvim/` declare `dependencies = { "poryatlas/devon.nvim" }` in their plugin specs and call `require("devon")` directly. They check `devon.api_level` and `devon.has(...)`, report actionable upgrade guidance for missing capabilities, and use `"<client>:<op>"` progress keys. The host alone calls `devon.setup()`. Clients run with Devon's defaults independently of Azalea, Catppuccin, `fzf-lua`, and `lazy.nvim`, and automatically share the host's styling and progress slot inside Azalea.

<a name="plugin-matrix"></a>

## 5. Curated Plugin Matrix

### REQ-CORE-02

Count only unique Git plugin repositories. The matrix contains **16 Core + 12 Tier-2 Opt-In + 4 Tier-3 Catalog = 32 repositories**. Track Neovim built-ins, same-repo `mini.nvim` modules, Tree-sitter parser artifacts, and external CLIs separately.

<a name="tier-1"></a>

#### Tier 1 — Core (16 repositories)

The installer provisions all Core repositories. Activation depends on their roles and local settings. As of `v0.3.0`, enable `features.oil` explicitly to edit directories with `-`. Repositories 1–9 ship in `v0.1` and repositories 10–16 follow in `v0.2`.

| # | Repository | Role and configuration |
| --- | --- | --- |
| 1 | `folke/lazy.nvim` | Standalone plugin manager with `install.missing = false` and `checker.enabled = false`. |
| 2 | `nvim-mini/mini.nvim` | 5 Core modules. `mini.surround` uses `gs`. `mini.statusline` adds a single-line LSP and action progress segment. `mini.icons` defaults to `style = "ascii"` with opt-in `"glyph"`. `mini.bufremove` uses `<leader>bd`. `mini.input` provides floating `vim.ui.input`. |
| 3 | `poryatlas/devon.nvim` | `v0.2.1` supplies native windows, layouts, keyboard help, trees, tables, streaming logs, live filters, confirmation, explicit copying, and shared progress. See the [Base UI contract](#base-ui) and [toolkit design](UI_TOOLKIT_DESIGN.md). |
| 4 | `folke/which-key.nvim` | Keep triggers empty by default. Open project groups with `<leader>?` or enable delayed Space hints in Normal mode. Hide empty groups. |
| 5 | `catppuccin/nvim` | Default RGB dark scheme `catppuccin-mocha`. Apply after confirmed truecolor through `VimEnter` or `OptionSet termguicolors`, with native `default` as fallback. Stay enabled when `colorscheme` is unset or selects any `catppuccin*` flavor (`catppuccin`, `catppuccin-mocha`, `catppuccin-macchiato`, `catppuccin-frappe`, `catppuccin-latte`), and set `enabled = false` automatically only when `local.lua` selects a non-Catppuccin scheme. |
| 6 | `folke/flash.nvim` | Normal-mode jump labels on `<leader>j` only. Set `modes.char.enabled = false` and `modes.search.enabled = false`. Load on invocation. |
| 7 | `ibhagwan/fzf-lua` | Files, grep, buffers, symbols, and `vim.ui.select` with `{ no_hide = true }`. Bind `fzf`, `rg`, and `fd` explicitly and use the Git root as picker cwd in repositories. |
| 8 | `stevearc/oil.nvim` | Still provisioned during migration. Enable `features.oil` to edit a directory with `-`. Devon handles `nvim .`. |
| 9 | `MagicDuck/grug-far.nvim` | Open a project replacement preview with `<leader>fr` or the existing `<leader>sr`. From project search, `Alt-x` preserves the query including literal line breaks, matching mode, directory and filters. |
| 10 | `nvim-treesitter/nvim-treesitter` | `main`, `lazy = false`, for highlighting, folds, and queries, with a separate lifecycle for prebuilt or staged parsers. |
| 11 | `nvim-treesitter/nvim-treesitter-textobjects` | `main`, sole owner of the AST text objects `af`, `if`, `ac`, `ic`, `aa`, and `ia`. |
| 12 | `neovim/nvim-lspconfig` | Server definitions with native `vim.lsp.config` and `vim.lsp.enable`. C++ defaults to `clangd`, with explicit project override `ccls -v=-2`. |
| 13 | `saghen/blink.cmp` | `v1.x` completion. Register capabilities before the first LSP `initialize`. Set `fuzzy.prebuilt_binaries.download = false` and use a verified glibc-2.17+ Rust matcher or explicit Lua fallback. |
| 14 | `stevearc/conform.nvim` | Explicit formatting on `<leader>cf`. Default `autoformat = false`. For C/C++, pass stdin and the real filename with `-assume-filename`. Disable implicit LSP fallback. |
| 15 | `lewis6991/gitsigns.nvim` | `BufReadPre` hunk signs, navigation, stage/reset/preview, on-demand blame, and large-file downgrade. |
| 16 | `tpope/vim-fugitive` | `:Git`, `:Gclog`, `:Gdiffsplit`, and `:Git difftool --name-status` with native `inline:char,linematch:40` diffs. |

<a name="tier-2"></a>

#### Tier 2 — First-Class Opt-In (12 repositories and 4 same-repo modules)

All are disabled by default and enabled through `features.*` in `lua/azalea/local.lua`. The `plenary.nvim` and `nui.nvim` dependencies are exclusive to Tier 3.

| Same-repo module (0 extra repositories) | Role and configuration |
| --- | --- |
| `mini.ai` | Additional text objects. Use `aN`/`iN` and `aL`/`iL` to preserve native Visual `an`/`in`. |
| `mini.pairs` | Automatic pairs. |
| `mini.tabline` | Buffer labels. |
| `mini.notify` | Compact, borderless one-shot notifications with `lsp_progress.enable = false`. |

| # | Additional repository | Role and configuration |
| --- | --- | --- |
| 1 | `folke/ts-comments.nvim` | Context-sensitive comment strings with the native comment mappings. |
| 2 | `stevearc/quicker.nvim` | Improve quickfix display with `ft = "qf"` and `highlight.load_buffers = false`. |
| 3 | `nvim-treesitter/nvim-treesitter-context` | Syntax context with `max_lines = 3` and an explicit toggle. |
| 4 | `MeanderingProgrammer/render-markdown.nvim` | `ft = "markdown"`, Azalea-owned ASCII marker configuration overrides when `icon_style = "ascii"` (avoiding Private Use Area glyphs), and `:RenderMarkdown buf_toggle`. |
| 5 | `stevearc/aerial.nvim` | Legacy opt-in for `:AerialToggle` and `:AerialOpen` during migration. Use `<leader>co` for the built-in outline. |
| 6 | `j-hui/fidget.nvim` | Optional LSP progress display. It takes over LSP progress from the statusline while tool-action progress stays in the statusline. Leave its notification override off. |
| 7 | `folke/lazydev.nvim` | Neovim Lua development support. |
| 8 | `dchinmay2/clangd_extensions.nvim` | Optional `clangd` actions from the mirror of `p00f/clangd_extensions.nvim`. Count only the selected mirror. |
| 9 | `rafamadriz/friendly-snippets` | Optional completion snippets. Verify C++ `#guard` explicitly because the leading `#` can interfere with keyword-based expansion. |
| 10 | `mfussenegger/nvim-lint` | Explicit linters for diagnostics without an active owner in LSP. |
| 11 | `esmuellert/codediff.nvim` | `v4.x` explicit enhanced diff with native UI following removal of the `nui.nvim` dependency. Set `VSCODE_DIFF_NO_AUTO_INSTALL=1` and `CODEDIFF_WATCHER_NO_AUTO_INSTALL=1` and precheck `libgomp.so.1`. |
| 12 | `mason-org/mason.nvim` | `PATH = "skip"`, manual `:Mason` provisioning on compatible glibc hosts only, with automatic installer integrations omitted. |

Enable switches under `features` in the active profile. Reinstall in the original mode for new repositories. Disabled checkouts can remain on disk. Toggle views with `:TSContext toggle`, `:RenderMarkdown buf_toggle` and `:AerialToggle`. Use `:ClangdAST` to inspect clangd's syntax tree. Run `:AzaleaLint` explicitly for `shellcheck` in a shell buffer without an attached LSP. Blink `v1.10.2` uses the Lua matcher. For CodeDiff `v4.2.2`, check prerequisites, then build the engine manually or explicitly run `:CodeDiff install` and restart. Use Mason manually through `:Mason`.

<a name="tier-3"></a>

#### Tier 3 — External Neovim-Frontend Tool Catalog (4 repositories)

These reserved entries are outside v0.3. They remain disabled. The current installer does not provision them.

| Repository or integration | Role and configuration |
| --- | --- |
| `pwntester/octo.nvim` | Pull request and issue workflows. Depends on `nvim-lua/plenary.nvim`, reuses `fzf-lua` via `picker = "fzf-lua"`, sets `file_panel = { icons = false }` (or wires a Core `mini.icons` callback) so `nvim-web-devicons` is never required, binds `gh_cmd` to the resolved `gh` executable, and defers `setup()` until command invocation. `gh-tui-tools/gh-review.nvim` is a zero-dependency PR-only alternative outside the curated count. |
| `kawre/leetcode.nvim` | Depends on Tier-3 `nvim-lua/plenary.nvim` and `MunifTanjim/nui.nvim` and reuses Core `fzf-lua`. Start with `:Leet` in an empty session. |
| `nvim-lua/plenary.nvim` | Shared dependency strictly isolated to Tier 3 due to upstream maintenance wind-down. Count it once. |
| `MunifTanjim/nui.nvim` | Pin `0.4.0` at commit `f535005e6ad1016383f24e39559833759453564e`. Exclusive to Tier 3 as a dependency of optional `leetcode.nvim`. |
| Native-terminal TUIs | Run an explicitly bound external executable such as `lazygit` through native `:terminal`. This adds 0 plugin repositories. |
| Monorepo `subdir` client | Catalog entry declares a pinned `commit` (full SHA) and relative `subdir`. `install.sh --tools <id>` manages the backend and external checkout, verifying `HEAD` matches the pinned commit before mounting the validated client with `dir = "<checkout>/clients/nvim"`. The client declares `dependencies = { "poryatlas/devon.nvim" }` and calls `require("devon")` directly. The packaging pattern itself adds 0 plugin repositories. |

<a name="local-configuration"></a>

## 6. Local Configuration and Single Ownership

Load optional overrides from gitignored `lua/azalea/local.lua`. Core supplies the same defaults when the file is absent. The file returns a Lua table with these fields.

| Field | Default and contract |
| --- | --- |
| `colorscheme` | Unset by default (defaults to `catppuccin-mocha` on confirmed RGB terminals). Selecting any `catppuccin*` flavor keeps the Core Catppuccin provider enabled under the truecolor gate; selecting a non-Catppuccin scheme disables the Core Catppuccin spec and applies the override. |
| `icon_style` | `"ascii"` by default. Choose `"glyph"` explicitly. |
| `statusline.style` | Defaults to `"powerline"`. With `icon_style = "glyph"`, accepts `"powerline"`, `"slant"`, `"bubbles"`, or `"blocks"`. ASCII mode always uses flat blocks. Invalid values produce a warning and restore the default. |
| `autoformat` | Defaults to `false`. Opt in to format ordinary writable C/C++ files before saving. Skip large and plain reads. |
| `largefile` | Optional threshold table `{ max_bytes = 1048576, max_lines = 25000 }` (1 MiB or 25,000 lines, inclusive) for the automatic large-file reading tier. |
| `features.*` | All default to `false`. Includes 12 opt-in repositories, 4 shared modules, `osc52_bidirectional`, `oil` and `window_keys`. Window keys add Normal-mode `Ctrl-H/J/K/L`, `<leader>-`, `<leader>\|` and `<leader>we`. |
| `browser` | `layout` uses `shared` or `stacked`. `follow` uses `gentle`, `static` or `full`. The first option is the default. `sources` maps filetypes to `treesitter` (default) or `lsp`, with fallback when unavailable. |
| `browser.kinds` | Optional per-filetype list of symbol kinds for the compact outline, e.g. `cpp = { "Namespace", "Class", "Struct", "Function", "Method", "Field" }`. Use LSP kind names or `TypeAlias`. Press `a` to show all results from the active source. |
| `navigation.gd` | Default `lsp` uses a buffer mapping when LSP attaches, preserves existing mappings and falls back to Vim when no client supports definition lookup. Choose `native` to keep Vim's `gd` and use `<leader>cd` for LSP. |
| `completion.confirm` | `ctrl-y` by default. `enter` and `tab` also allow that key to accept a selection. Documentation follows a stable selection after 300 ms. |
| `keyhelp` | `auto_popup` is off. `delay` is 400 ms by default. `level` for `<leader>fk` is `minimal`, `standard` (default) or `extended`. |
| `sessions` | `auto_save` and `auto_restore` are independent and off by default. Save a snapshot only with a file open and only after a bare launch, a directory launch or a successful session restore. A bare interactive launch restores the newer readable save, preferring the manual save on a tie. `<leader>ss` and `<leader>sl` only use the manual file. |
| `tools.*` | Legacy switches for `octo`, `leetcode` and `lazygit`. All default to `false` and have no runtime entry points. |
| `toolchains` | Optional map of declared host executable paths (e.g., `clangd`, `clang_format`, `fzf`, `rg`, `fd`, `gh`) passed directly to consumers without mutating global `PATH`. |
| `managed` | Empty by default. For each local managed tool declare an absolute `path`, `platform` (such as `Linux-x86_64`), minimum `glibc` (such as `2.34`) and a trusted 64-digit hexadecimal `sha256`. Verification failure blocks the binding. |
| `projects` | Optional map keyed by trusted project root paths (expanded and canonicalized on load) for project-specific tool bindings, using `toolchains = { ... }` for plain CLI executables (such as `rg`, `fd`, `fzf`, `git`, `clang_format`) and structured entries such as `cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } }`. |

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

| Area | Single-owner invariant |
| --- | --- |
| Text objects | Neovim owns Visual `an`/`in`, Tree-sitter text objects own `af`/`if`/`ac`/`ic`/`aa`/`ia`, and optional `mini.ai` uses non-overlapping mappings. |
| UI, tables, and messages | Devon owns console-local controls, native-buffer data views, and keyed progress. The Azalea host bridge configures Devon once and registers the Core global prompt adapters. Select one one-shot notification renderer and one LSP progress display. |
| Git and diff | Gitsigns owns buffer hunks, Fugitive owns repository Git commands and history, and native diff is the default presentation. CodeDiff is an explicit enhanced viewer. |
| Lists and replace | Keep native quickfix and location lists canonical. Fzf-lua discovers results, Quicker improves quickfix presentation, and Grug Far owns preview and selective multi-file replacement. |
| Language and tools | One completion frontend, one formatter per action, and one diagnostic owner per rule. Isolate Tier-3 dependencies, including `plenary.nvim` and `nui.nvim`, to Tier-3 specs and code paths. |

<a name="toolchains"></a>

## 7. Toolchains and Language Support

### REQ-TOOL-01

Check the trusted project override, then the declared host executable, then the verified managed artifact. Use read-only host `PATH` discovery only when all three are unset. A broken explicit binding at any level stops resolution. Pass the selected executable and arguments directly to the consumer, and scope any environment changes to the subprocess. Keep the editor's global `PATH` intact. Report missing or incompatible commands and drift through `:checkhealth azalea`. Verify managed binaries by platform, ABI, and digest before use. Users prepare artifacts separately and declare them in a trusted profile. Mason installations do not gain trust automatically.

Managed tool verification reads the host glibc version through LuaJIT FFI and checks the executable with the system GNU `sha256sum`. Platform and minimum glibc requirements come from the trusted local record. Check additional shared library dependencies separately.

### REQ-TOOL-02

Separate parser builds from editing. Official `tree-sitter-cli` binaries can require `GLIBC_2.35`–`GLIBC_2.39`, depending on the binary, and official Neovim does not bundle a C++ parser. Pair prebuilt or staged parsers with compatible queries from the pinned Tree-sitter revision. Verify parser ABI, query loading, and C++ highlighting and folds with `tree-sitter-cli` absent from the editing environment. Any parser compilation or download is an explicit provisioning operation.

C/C++ leads `v0.2`. Use `clangd` by default and respect project compilation databases and formatter settings, including out-of-tree builds. Allow an explicit project binding to `ccls -v=-2`. Use native LSP lifecycle with `nvim-lspconfig` definitions, `blink.cmp` capabilities before initialization, and one resolved formatter through `conform.nvim`. Report a missing formatter without falling back to LSP. Qualify C/C++, Go, Lua, Python, Markdown, Rust, Shell, and YAML/JSON/TOML for `v1.0`.

<a name="external-tools"></a>

## 8. External Neovim-Frontend Tools (deferred design)

### REQ-FE-01

Keep the catalog pure data and independent of editor core. An entry declares its ID, backend binding, client package or terminal entry point, optional monorepo `subdir` and pinned `commit` (full SHA), compatibility requirements, activation command, and timed health probe. Provision each requested tool through `install.sh --tools <id>`. Restore standalone Git plugins against `lazy-lock.json`. Keep externally managed checkouts outside the `lazy.nvim` data directory, verify the checkout's `HEAD` matches the declared pinned `commit`, and mount its client from a validated local `dir`.

A standalone client uses its repository root. A monorepo client uses a relative `subdir`, such as `clients/nvim`. Validate canonical paths in staging. Reject traversal, checkout escapes, and symlinks that leave the selected client subtree, including symlinks to sibling paths within the same checkout. Preserve client runtime content and verify that `plugin/`, `after/`, and help tags work through `dir`.

### REQ-FE-02

Launch frontends and terminal tools on explicit activation using the resolved backend and bounded subprocess execution for probes. Startup and `:checkhealth azalea` start 0 daemons. Report a missing, incompatible, or timed-out backend passively. The external tool owns authentication and domain logic. Keep credentials and writable tool state outside editor core, the plugin lock, and shared diagnostics.

<a name="operations"></a>

## 9. Operational Policies and Verification

### REQ-OPS-01

Set `mouse = ""` and leave `unnamedplus` unset for keyboard-only SSH use. Copy-only OSC 52 is the default. Ordinary `yy` and `p` use internal registers. Explicit `"+y` sends OSC 52 copy and caches text and register type for the session. Explicit `"+p` uses that cache without a remote clipboard query. Use the terminal paste action to read the external clipboard. Enable OSC 52 queries only with `features.osc52_bidirectional = true`.

Capture outgoing copy bytes and the absence of default queries in a PTY. Record direct SSH and tmux settings, including terminfo, `Ms`, `set-clipboard`, or `allow-passthrough` as applicable.

### REQ-OPS-02

Start the tunable large-file tier at **1 MiB or 25,000 lines**, checking size before reading and line count afterward. Retain filetype, highlighting, folds, and semantic tokens where available. Defer auxiliary blame, idle lint, inlay hints, automatic previews, repeated symbol refresh, and decorative redraws. Keep animations off by default. Use `:AzaleaPlainRead [file]` for read-only viewing without highlighting. Use `:AzaleaPlainRead!` only to discard unsaved edits. Return to normal reading with `:edit`.

With verified C/C++ parsers, defer automatic Tree-sitter highlighting and expression folds for large buffers that reach **100,000 lines or 8 MiB**. Use native syntax highlighting with a 300-line synchronization limit and open indentation folds. Long multiline comments can lose highlighting after a distant jump. Keep text objects and outlines available on demand. `<leader>cz` parses on request and closes only matching indented bodies. Show progress in the statusline and cancel pending fold changes on a second press, an edit or leaving the window. Keep other windows and existing folds intact.

Use the nearest ancestor `.git` marker for repository cwd, including linked worktrees. Outside a repository use the deepest attached LSP workspace containing the buffer, then window-local cwd. Inspect the selected root with `:AzaleaRoot`. Language server workspace, compilation database, and formatter configuration discovery retain their own project rules.

### REQ-OPS-03

| Verification tier | Required evidence |
| --- | --- |
| Offline headless | Isolated smoke and contract checks on Neovim `0.12.0`, `0.12.6` and `0.13.0` for startup with networking blocked, installer backup and restore, locked plugin SHAs and loading, parser/query runtime, UI, and catalog boundaries. Allow up to 5,000 ms from invoking `:checkhealth azalea` to reading the completed report, including asynchronous rendering. |
| PTY / OSC 52 | Keyboard-only behavior, outgoing copy bytes, session-cached paste, and query behavior in direct SSH and tmux scenarios. |
| Live LSP / external frontend | Real servers, formatters, and explicitly activated external tools on representative projects and qualified platforms. Record any authenticated scenario separately. |

Report commands, versions, and pass, fail, or unavailable results for each tier. Calibrate startup and SSH byte budgets against a documented baseline before `v1.0`.
