**English** · [简体中文](PRD.zh-CN.md) · [Back to README](../README.md) · [Roadmap](ROADMAP.md)

<a name="prd"></a>

# Azalea.nvim Product Requirements

<a name="product-scope"></a>

## 1. Product Scope and Status

`poryatlas/azalea.nvim` takes its name from Azalea Town in Johto. The [icon depicts Slowpoke Well](../assets/icon.png). The project uses the [MIT License](../LICENSE), Copyright 2026 Pory Atlas. This repository is in the specification and roadmap phase before `v0.1` implementation.

1. **Native-first Neovim configuration.** Build from scratch on Neovim 0.12+ and standalone `folke/lazy.nvim`, with zero inheritance from third-party distributions. Prioritize C/C++ in a multi-language editor with keyboard-only SSH, explicit formatting and toolchain bindings, responsive large-file reading, and a shared Base UI in `lua/azalea/ui/`.
2. **Neovim-frontend tool management.** Use the POSIX `install.sh` and a decoupled, opt-in catalog for standalone plugins, native-terminal TUIs, and monorepo clients. External tools own their domain logic and credentials. Provide passive, time-bounded probes through `:checkhealth azalea`.

<a name="native-editor"></a>

## 2. Platform and Native Editor

### REQ-CORE-01

The API floor is **Neovim >= 0.12.0** and the reference version is **0.12.6**. Advance the reference as the latest stable release becomes jointly supported by the curated plugins. Official Linux x86-64 prebuilt Neovim requires `GLIBC_2.34`. Probe the selected Neovim executable first; if the probe fails on an older-glibc Linux server (e.g., glibc 2.32), document and support building a supported Neovim version from source. Note that `lazy.nvim`'s default partial-clone path requires Git >= 2.19, so `install.sh` uses a compatible Git checkout path on older Git hosts.

| Native capability | Default or explicit action |
| --- | --- |
| Editing | `gc` and `gcc` for comments, Visual `an` and `in` for incremental AST selection, uppercase marks `mA`–`mZ`, and persistent `undofile`. |
| LSP and lists | Native `vim.lsp.config`, `vim.lsp.enable`, `vim.diagnostic`, quickfix, and location lists. |
| Undo | `<leader>uu` loads `:packadd nvim.undotree` on demand. Restrict it to ordinary modifiable buffers with `readonly` off because Undotree cursor motion mutates undo state even with `readonly` set. |
| Diff | Native diff uses `inline:char,linematch:40`. Document `:packadd nvim.difftool` and recommend a dedicated tab. |
| Session and terminal | A thin, explicit `:mksession` wrapper and a thin `:terminal` wrapper that reuses one named split. |
| Terminal UI | Keyboard-only SSH and copy-only OSC 52 by default. Provide the large-file reading tier. Keep experimental `vim._core.ui2` off. |

<a name="installer-contract"></a>

## 3. Installer and Plugin Lock

### REQ-INSTALL-01

`install.sh` is a lightweight POSIX shell entry point. Each operation reports its result and the next actionable diagnostic when it fails.

| Planned invocation | Contract |
| --- | --- |
| `sh install.sh --check` | Run a read-only probe of the selected Neovim executable, version, Git version, platform, and required tool bindings. Report missing or incompatible inputs and recommend the source-build or older-Git path when a probe fails. |
| `sh install.sh --install` | Stage and verify the configuration and locked plugins, then publish a copy by default. Back up the affected XDG config, data, state, and cache directories under a timestamped restore ID outside the repository checkout (default `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`) before replacing them. |
| `sh install.sh --install --symlink` | Use the same verification and backup procedure and link the configuration to the selected checkout. |
| `sh install.sh --restore <id>` | Validate the backup record and restore the affected XDG directories to their recorded state. |
| `sh install.sh --tools <id>` | Explicitly provision the selected catalog tool. Manage backend binaries and pinned external checkouts outside the plugin manager's data directory. |

Resolve the effective XDG paths, such as `~/.config/nvim` for the default config location. Stage and verify with isolated XDG roots. Store timestamped backups outside the repository checkout (default `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`). Record which affected paths were absent, present directories, or symlinks so restore can recover the prior layout, including removing paths the installation created. Validate all restore destinations and preserve unrelated XDG entries. A staging or verification failure leaves the current installation intact. A failed publication must leave the timestamped backup available for recovery.

### REQ-INSTALL-02

Ship `lazy-lock.json` in Git with complete plugin commit SHAs, including the revision used to bootstrap standalone `folke/lazy.nvim`. Because upstream `:Lazy restore` only updates already-installed repositories and writes its configured lockfile, fresh installations populate the selected repositories by cloning and checking out each pinned commit from the shipped lock (using a checkout path that works without Git >= 2.19 partial clones). When invoking `:Lazy restore` over already-populated checkouts, point `lazy.nvim` at a disposable copy of the lockfile so the shipped `lazy-lock.json` stays strictly read-only. Compare every selected repository's actual `HEAD` SHA against the original shipped `lazy-lock.json` and verify loadability in staging; unselected Tier-2 and Tier-3 entries may remain absent. A missing or mismatched selected checkout, failed fetch, or unloadable selected plugin fails provisioning. Update `lazy-lock.json` deliberately as part of a reviewed plugin upgrade.

Never invoke `nvim --headless "+Lazy! sync" +qa` during installation or updates. That command can delete legacy directories, advance beyond the shipped revisions, rewrite `lazy-lock.json`, and exit 0 after a failed Git fetch. Require revision and loadability evidence from the staged configuration before publication.

Set `install.missing = false` and `checker.enabled = false` in `lazy.nvim`. Ordinary startup loads provisioned packages with zero network I/O. Track parser artifacts and external executable compatibility separately from the Git plugin lock.

<a name="base-ui"></a>

## 4. Base UI for External-Tool Controls

### REQ-UI-01

| Component | Responsibility |
| --- | --- |
| `MunifTanjim/nui.nvim` | Pin release `0.4.0`, commit `f535005e6ad1016383f24e39559833759453564e`, to avoid a reproducible `NuiTree` sibling row-lookup regression on upstream `main` ([issue #421](https://github.com/MunifTanjim/nui.nvim/issues/421)). Use `Layout`, `Popup`, and `Split` for multi-pane layouts, `Tree` for trees, `Menu` for keyboard confirmation, and `Input` with `on_change` for console-local live filtering. Preserve tree expansion and selection by backend ID, rebuild fresh render nodes, and call `layout:update()` on `VimResized`. |
| Native text buffers | Own all dynamic multilingual tables and streaming logs. Identify each row by stable backend ID and style cells with extmarks over actual byte ranges. Native buffers avoid `NuiTable` multibyte and CJK cell-offset corruption and preserve native `/` search, internal `yy` yanking, and explicit `"+y` OSC 52 copying. On a 500-row two-column workload (1,001 lines on Neovim `0.12.6`), native full redraw took ~0.24 ms median versus ~7.43 ms for `NuiTable:render()`. |
| Global `vim.ui.input` and `vim.ui.select` | Use Core `mini.input` for the global floating `vim.ui.input` prompt (waiting for user submission while keeping editor events and background subprocess log streaming responsive). Register Core `fzf-lua` with `{ no_hide = true }` so Escape delivers `(nil, nil)` exactly once. Both adapters add zero repositories. |
| Notifications and progress | Use native `vim.notify` for one-shot messages and warnings. Render replaceable single-line LSP and tool-action progress in a custom `mini.statusline` segment. `mini.statusline.section_lsp()` reports only the attached client count. Opt-in `mini.notify` is compact and borderless with `lsp_progress.enable = false` to avoid token collisions across same-name clients. |

### REQ-UI-02

Expose the following public contract from `lua/azalea/ui/`.

| Interface | Contract |
| --- | --- |
| `ui.setup()` | Initialize Base UI defaults and adapters. |
| `ui.popup_opts(role, title)` | Return consistent popup options for `panel`, `detail`, or `prompt` with styling for `catppuccin-mocha`. |
| `ui.table` | Provide native multilingual table rendering with cell byte ranges and stable backend-ID row selection. |
| `ui.prompt(opts, done) -> cancel` | Console-local asynchronous `NuiInput` adapter (supporting `on_change` live filtering) that immediately returns a `cancel` function to the caller before input completes, rather than wrapping blocking `mini.input`. |
| `ui.confirm(opts, done)` | Open a keyboard confirmation menu with Cancel preselected. |
| `ui.notify(text, level?, opts?)` | Send a one-shot notification through the configured renderer. |
| `ui.status()` | Expose the current replaceable progress segment. |

Standalone packages under `clients/nvim/` rely on standard highlight groups, `vim.ui.*`, and at most one optional dependency on `MunifTanjim/nui.nvim`. Azalea injects styling and status callbacks through each client's `setup()`. The client works independently of Azalea, Catppuccin, `fzf-lua`, and `lazy.nvim`.

<a name="plugin-matrix"></a>

## 5. Curated Plugin Matrix

### REQ-CORE-02

Count only unique Git plugin repositories. The matrix contains **16 Core + 12 Tier-2 Opt-In + 3 Tier-3 Catalog = 31 repositories**. Track Neovim built-ins, same-repo `mini.nvim` modules, Tree-sitter parser artifacts, and external CLIs separately.

<a name="tier-1"></a>

#### Tier 1 — Core (16 repositories)

All Core repositories are enabled by default, with conditional loading for their roles and local overrides.

| # | Repository | Role and configuration |
| --- | --- | --- |
| 1 | `folke/lazy.nvim` | Standalone plugin manager with `install.missing = false` and `checker.enabled = false`. |
| 2 | `nvim-mini/mini.nvim` | 5 Core modules. `mini.surround` uses `gs`. `mini.statusline` adds a single-line LSP and action progress segment. `mini.icons` defaults to `style = "ascii"` with opt-in `"glyph"`. `mini.bufremove` uses `<leader>bd`. `mini.input` provides floating `vim.ui.input`. |
| 3 | `MunifTanjim/nui.nvim` | Base UI layouts, trees, menus, and live-filter prompts, pinned to `0.4.0` (`f535005e`). |
| 4 | `folke/which-key.nvim` | Manual key discovery on `<leader>?` with `triggers = {}`. |
| 5 | `catppuccin/nvim` | Default RGB dark scheme `catppuccin-mocha`. Apply after confirmed truecolor through `VimEnter` or `OptionSet termguicolors`, with native `default` as fallback. Stay enabled when `colorscheme` is unset or selects any `catppuccin*` flavor (`catppuccin`, `catppuccin-mocha`, `catppuccin-macchiato`, `catppuccin-frappe`, `catppuccin-latte`), and set `enabled = false` automatically only when `local.lua` selects a non-Catppuccin scheme. |
| 6 | `folke/flash.nvim` | Normal-mode jump labels on `<leader>j` only. Set `modes.char.enabled = false` and `modes.search.enabled = false`. Load on invocation. |
| 7 | `ibhagwan/fzf-lua` | Files, grep, buffers, symbols, and `vim.ui.select` with `{ no_hide = true }`. Bind `fzf`, `rg`, and `fd` explicitly and use the Git root as picker cwd in repositories. |
| 8 | `stevearc/oil.nvim` | Buffer-style directory editing with early registration for `nvim .`. |
| 9 | `MagicDuck/grug-far.nvim` | Multi-file preview and selective search/replace on `<leader>sr`, with Git-root cwd in repositories. |
| 10 | `nvim-treesitter/nvim-treesitter` | `main`, `lazy = false`, for highlighting, folds, and queries, with a separate lifecycle for prebuilt or staged parsers. |
| 11 | `nvim-treesitter/nvim-treesitter-textobjects` | `main`, sole owner of the AST text objects `af`, `if`, `ac`, `ic`, `aa`, and `ia`. |
| 12 | `neovim/nvim-lspconfig` | Server definitions with native `vim.lsp.config` and `vim.lsp.enable`. C++ defaults to `clangd`, with explicit project override `ccls -v=-2`. |
| 13 | `saghen/blink.cmp` | `v1.x` completion. Register capabilities before the first LSP `initialize`. Set `fuzzy.prebuilt_binaries.download = false` and use a verified glibc-2.17+ Rust matcher or explicit Lua fallback. |
| 14 | `stevearc/conform.nvim` | Explicit formatting on `<leader>cf`. Default `autoformat = false`. For C/C++, pass stdin and the real filename with `-assume-filename`. Disable implicit LSP fallback. |
| 15 | `lewis6991/gitsigns.nvim` | `BufReadPre` hunk signs, navigation, stage/reset/preview, on-demand blame, and large-file downgrade. |
| 16 | `tpope/vim-fugitive` | `:Git`, `:Gclog`, `:Gdiffsplit`, and `:Git difftool --name-status` with native `inline:char,linematch:40` diffs. |

<a name="tier-2"></a>

#### Tier 2 — First-Class Opt-In (12 repositories and 4 same-repo modules)

All are disabled by default and enabled through `features.*` in `lua/azalea/local.lua`.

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
| 5 | `stevearc/aerial.nvim` | Optional symbol outline whose C++ `filter_kind` includes `Namespace`. |
| 6 | `j-hui/fidget.nvim` | Optional LSP progress display. It takes over LSP progress from the statusline while tool-action progress stays in the statusline. Leave its notification override off. |
| 7 | `folke/lazydev.nvim` | Neovim Lua development support. |
| 8 | `dchinmay2/clangd_extensions.nvim` | Optional `clangd` actions from the mirror of `p00f/clangd_extensions.nvim`. Count only the selected mirror. |
| 9 | `rafamadriz/friendly-snippets` | Optional completion snippets. Verify C++ `#guard` explicitly because the leading `#` can interfere with keyword-based expansion. |
| 10 | `mfussenegger/nvim-lint` | Explicit linters for diagnostics without an active owner in LSP. |
| 11 | `esmuellert/codediff.nvim` | `v4.x` explicit enhanced diff. Set `VSCODE_DIFF_NO_AUTO_INSTALL=1` and `CODEDIFF_WATCHER_NO_AUTO_INSTALL=1` and precheck `libgomp.so.1`. |
| 12 | `mason-org/mason.nvim` | `PATH = "skip"`, manual `:Mason` provisioning on compatible glibc hosts only, with automatic installer integrations omitted. |

<a name="tier-3"></a>

#### Tier 3 — External Neovim-Frontend Tool Catalog (3 repositories)

All catalog entries are disabled by default and enabled through `tools.*` in `lua/azalea/local.lua`.

| Repository or integration | Role and configuration |
| --- | --- |
| `pwntester/octo.nvim` | Pull request and issue workflows. Depends on `nvim-lua/plenary.nvim`, reuses `fzf-lua` via `picker = "fzf-lua"`, sets `file_panel = { icons = false }` (or wires a Core `mini.icons` callback) so `nvim-web-devicons` is never required, binds `gh_cmd` to the resolved `gh` executable, and defers `setup()` until command invocation. `gh-tui-tools/gh-review.nvim` is a zero-dependency PR-only alternative outside the curated count. |
| `kawre/leetcode.nvim` | Uses `nvim-lua/plenary.nvim` and reuses Core `nui.nvim` and `fzf-lua`. Start with `:Leet` in an empty session. |
| `nvim-lua/plenary.nvim` | Shared dependency strictly isolated to Tier 3 due to upstream maintenance wind-down. Count it once. |
| Native-terminal TUIs | Run an explicitly bound external executable such as `lazygit` through native `:terminal`. This adds 0 plugin repositories. |
| Monorepo `subdir` client | Catalog entry declares a pinned `commit` (full SHA) and relative `subdir`. `install.sh --tools <id>` manages the backend and external checkout, verifying `HEAD` matches the pinned commit before mounting the validated client with `dir = "<checkout>/clients/nvim"`. Azalea integrates its optional `nui.nvim` support and injects the relevant `lua/azalea/ui/` callbacks. The packaging pattern itself adds 0 plugin repositories. |

<a name="local-configuration"></a>

## 6. Local Configuration and Single Ownership

Load optional overrides from gitignored `lua/azalea/local.lua`. Core supplies the same defaults when the file is absent. The file returns a Lua table with these fields.

| Field | Default and contract |
| --- | --- |
| `colorscheme` | Unset by default (defaults to `catppuccin-mocha` on confirmed RGB terminals). Selecting any `catppuccin*` flavor keeps the Core Catppuccin provider enabled under the truecolor gate; selecting a non-Catppuccin scheme disables the Core Catppuccin spec and applies the override. |
| `icon_style` | `"ascii"` by default. Choose `"glyph"` explicitly. |
| `autoformat` | `false` by default. Opt in explicitly to format on save. |
| `features.*` | Boolean switches, all `false` by default. They cover each Tier-2 module and `features.osc52_bidirectional`. |
| `tools.*` | Boolean switches keyed by catalog ID, all `false` by default. Reference IDs are `octo`, `leetcode`, and `lazygit`. Enabling a tool makes its entry point available after provisioning. |
| `toolchains` | Optional map of declared host executable paths (e.g., `clangd`, `clang_format`, `fzf`, `rg`, `fd`, `gh`) passed directly to consumers without mutating global `PATH`. |
| `projects` | Optional map keyed by trusted canonical project root paths for project-specific tool bindings, using structured entries such as `cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } }` or a project-specific formatter executable. |

```lua
return {
  colorscheme = nil,
  icon_style = "ascii",
  autoformat = false,
  features = {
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
  projects = {
    -- ["~/src/example-cpp"] = {
    --   cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } },
    -- },
  },
}
```

| Area | Single-owner invariant |
| --- | --- |
| Text objects | Neovim owns Visual `an`/`in`, Tree-sitter text objects own `af`/`if`/`ac`/`ic`/`aa`/`ia`, and optional `mini.ai` uses non-overlapping mappings. |
| UI, tables, and messages | `nui.nvim` owns layout, trees, menus, and console-local input. Native buffers own dynamic tables and logs. The Core adapters own the global prompts. Select one one-shot notification renderer and one LSP progress display. |
| Git and diff | Gitsigns owns buffer hunks, Fugitive owns repository Git commands and history, and native diff is the default presentation. CodeDiff is an explicit enhanced viewer. |
| Lists and replace | Keep native quickfix and location lists canonical. Fzf-lua discovers results, Quicker improves quickfix presentation, and Grug Far owns preview and selective multi-file replacement. |
| Language and tools | One completion frontend, one formatter per action, and one diagnostic owner per rule. Keep Tier-3 dependencies and `plenary.nvim` out of Core and Tier-2 specs and code paths. |

<a name="toolchains"></a>

## 7. Toolchains and Language Support

### REQ-TOOL-01

Resolve executables from a trusted project override, then a declared host executable, then a verified managed artifact. Pass the selected executable and arguments directly to the consumer, and scope any environment changes to the subprocess. Keep the editor's global `PATH` intact. Report missing or incompatible commands and drift through `:checkhealth azalea`. Verify managed binaries by platform, ABI, and digest before use.

### REQ-TOOL-02

Separate parser builds from editing. Official `tree-sitter-cli` binaries can require `GLIBC_2.35`–`GLIBC_2.39`, depending on the binary, and official Neovim does not bundle a C++ parser. Pair prebuilt or staged parsers with compatible queries from the pinned Tree-sitter revision. Verify parser ABI, query loading, and C++ highlighting and folds with `tree-sitter-cli` absent from the editing environment. Any parser compilation or download is an explicit provisioning operation.

C/C++ leads `v0.2`. Use `clangd` by default and respect project compilation databases and formatter settings, including out-of-tree builds. Allow an explicit project binding to `ccls -v=-2`. Use native LSP lifecycle with `nvim-lspconfig` definitions, `blink.cmp` capabilities before initialization, and one resolved formatter through `conform.nvim`. Report a missing formatter without falling back to LSP. Qualify C/C++, Go, Lua, Python, Markdown, Rust, Shell, and YAML/JSON/TOML for `v1.0`.

<a name="external-tools"></a>

## 8. External Neovim-Frontend Tools

### REQ-FE-01

Keep the catalog pure data and independent of editor core. An entry declares its ID, backend binding, client package or terminal entry point, optional monorepo `subdir` and pinned `commit` (full SHA), compatibility requirements, activation command, and timed health probe. Provision each requested tool through `install.sh --tools <id>`. Restore standalone Git plugins against `lazy-lock.json`. Keep externally managed checkouts outside the `lazy.nvim` data directory, verify the checkout's `HEAD` matches the declared pinned `commit`, and mount its client from a validated local `dir`.

A standalone client uses its repository root. A monorepo client uses a relative `subdir`, such as `clients/nvim`. Validate canonical paths in staging. Reject traversal, checkout escapes, and symlinks that leave the selected client subtree, including symlinks to sibling paths within the same checkout. Preserve client runtime content and verify that `plugin/`, `after/`, and help tags work through `dir`.

### REQ-FE-02

Launch frontends and terminal tools on explicit activation using the resolved backend and bounded subprocess execution for probes. Startup and `:checkhealth azalea` start zero daemons. Report a missing, incompatible, or timed-out backend passively. The external tool owns authentication and domain logic. Keep credentials and writable tool state outside editor core, the plugin lock, and shared diagnostics.

<a name="operations"></a>

## 9. Operational Policies and Verification

### REQ-OPS-01

Set `mouse = ""` and leave `unnamedplus` unset for keyboard-only SSH use. Copy-only OSC 52 is the default. Ordinary `yy` and `p` use internal registers. Explicit `"+y` sends OSC 52 copy and caches text and register type for the session. Explicit `"+p` uses that cache without a remote clipboard query. Use the terminal paste action to read the external clipboard. Enable OSC 52 queries only with `features.osc52_bidirectional = true`.

Capture outgoing copy bytes and the absence of default queries in a PTY. Record direct SSH and tmux settings, including terminfo, `Ms`, `set-clipboard`, or `allow-passthrough` as applicable.

### REQ-OPS-02

Start the tunable large-file tier at **1 MiB or 25,000 lines**, checking size before reading and line count afterward. Retain filetype, highlighting, folds, and semantic tokens where available. Defer auxiliary blame, idle lint, inlay hints, automatic previews, repeated symbol refresh, and decorative redraws. Keep animations off by default. Provide an explicit plain-read path for pathological files.

Use the nearest ancestor `.git` marker for repository cwd, including linked worktrees. Outside a repository use the deepest attached LSP workspace containing the buffer, then window-local cwd. Make the chosen root inspectable. Language server workspace, compilation database, and formatter configuration discovery retain their own project rules.

### REQ-OPS-03

| Verification tier | Required evidence |
| --- | --- |
| Offline headless | Isolated smoke and contract checks on Neovim `0.12.0` and `0.12.6` for startup with networking blocked, installer backup and restore, locked plugin SHAs and loading, parser/query runtime, UI, and catalog boundaries. |
| PTY / OSC 52 | Keyboard-only behavior, outgoing copy bytes, session-cached paste, and query behavior in direct SSH and tmux scenarios. |
| Live LSP / external frontend | Real servers, formatters, and explicitly activated external tools on representative projects and qualified platforms. Record any authenticated scenario separately. |

Report commands, versions, and pass, fail, or unavailable results for each tier. Calibrate startup and SSH byte budgets against a documented baseline before `v1.0`.
