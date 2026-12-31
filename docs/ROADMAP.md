**English** · [简体中文](ROADMAP.zh-CN.md) · [Back to README](../README.md) · [PRD](PRD.md)

<a name="roadmap"></a>

# Azalea.nvim Roadmap

Azalea.nvim [`v0.1.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.1.0) was released on 2026-12-27 for Linux x86-64. See the [release record](V0.1_RELEASE.md#release-record) for the tested commit. Azalea.nvim [`v0.2.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.2.0) adds C/C++ and Git workflows on the same platform. See the [v0.2 release record](V0.2_RELEASE.md#release-record). [`v0.3.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.3.0) adds code reading and project navigation. See the [migration guide](V0.3_RELEASE.md#migration) and [verification results](V0.3_RELEASE.md#release-record). Later milestones describe planned work.

<a name="roadmap-overview"></a>

## Release Overview

| Release | Outcome | Initial target |
| --- | --- | --- |
| [v0.1](#v01) | A native-first editor, reversible installer, locked plugins, and Base UI. | Linux x86-64 with glibc |
| [v0.2](#v02) | C/C++ intelligence, Git workflows, and all Tier-2 opt-ins. | Linux reference target |
| [v0.3](#v03) | Code reading, project navigation and keyboard help. | Linux reference target |
| [v1.0](#v10) | Full language coverage, qualified platforms, calibrated budgets, and stable contracts. | Verified Linux and macOS targets |
| [Future](#future) | Additional platforms, catalog entries, and evaluation of non-experimental `ui2`. | Subject to qualification |

<a name="v01"></a>

## v0.1 — Installer, Native Editor, and Base UI

<a name="v01-deliverables"></a>

### Deliverables

- The POSIX installer supports `sh install.sh --check`, `--install`, and `--restore <id>`. Default to staged copy, offer `--symlink`, and keep timestamped backups of the affected managed XDG config and plugin data destinations outside the repository checkout (under `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`) while leaving live XDG state (`undo/`, `shada/`, sessions) and cache untouched. Probe the selected Neovim executable first and document the source-build path and older-Git checkout fallback when needed.
- Build on Neovim `0.12.0` with `0.12.6` as the reference. `lazy-lock.json` pins the first 9 [Core repositories](PRD.md#tier-1), including standalone `folke/lazy.nvim`. Populate selected repositories at their locked SHAs (or run `:Lazy restore` against a disposable lock copy), verify every selected `HEAD` SHA and plugin loadability against the original shipped lock, and allow unselected Tier-2/Tier-3 entries to remain absent. Disable startup installs and update checks.
- Add `poryatlas/devon.nvim` and a thin `lua/azalea/ui/` host bridge for theme setup, the global `mini.input` and `fzf-lua` adapters, and single-line `mini.statusline` progress. `lazy-lock.json` pins [Devon `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1) at commit `4cf867648d1e94c5e165c9962f5eead3babe3e5f`. Ship keyboard-only SSH defaults and the large-file reading tier. [Toolkit design](UI_TOOLKIT_DESIGN.md)
- Run `:checkhealth azalea` for passive diagnostics. CI checks shell syntax and runs the isolated suites on Neovim `0.12.0`, `0.12.6` and `0.13.0`.

To reproduce `v0.1.0`, use the tagged checkout and follow its [validation guide](../specs/001-v01-foundation/quickstart.md) to prepare the mirrors and export `AZALEA_PLUGIN_CACHE`. For each version, set `NVIM_BIN` to its absolute executable path and export it. From the repository root, run `sh tests/run.sh` for the offline suites, `sh tests/smoke.sh startup oil health` for startup checks and `python3 tests/pty_osc52_spec.py` for PTY evidence.

<a name="v01-exit-criteria"></a>

### Exit Criteria

- Exercise staged copy and symlink installs, restore both existing and initially absent paths, and reject incompatible executables, failed fetches, mismatched SHAs, and unloadable plugins before publication. Verify zero network I/O at ordinary startup and first-launch `nvim .`. [Installer contract](PRD.md#installer-contract)
- Verify Devon tree selection and expansion after refresh and resize, CJK table highlights and stable row selection, live logs while a prompt is open, and a single Escape cancellation callback. Run the same console fixture with only Devon and with the Azalea host bridge. [Base UI](PRD.md#base-ui)
- On all three Neovim versions, use the host PTY to verify continuous input, submission, Escape cancellation and restoration of terminal focus and mode. Complete repository review and pass hosted CI before release. [Release record and test results](V0.1_RELEASE.md)
- Report PTY copy-only OSC 52 evidence separately from headless CI results. Exercise representative large buffers and the plain-read path. [Operational requirements](PRD.md#operations)

<a name="v02"></a>

## v0.2 — C/C++ Intelligence, Git, and Tier-2 Opt-Ins

<a name="v02-deliverables"></a>

### Deliverables

- Pin `nvim-treesitter` and its text objects on `main`. Stage compatible parsers and queries independently of the editor, so editing has zero `tree-sitter-cli` runtime requirement.
- Add native `vim.lsp.config` and `vim.lsp.enable` with `nvim-lspconfig`, `blink.cmp` capabilities before the first LSP initialization, and explicit formatting through `conform.nvim`. Default to `clangd`, with project opt-in to `ccls -v=-2`, and keep `autoformat = false`.
- Add `gitsigns.nvim` for buffer hunks and `vim-fugitive` for repository workflows. Ship all Tier-2 opt-ins, **12 repositories and 4 same-repo `mini.nvim` modules**, with all flags off by default.
- Show centered shortcut hints on blank interactive startup, group project shortcuts by task and keep the statusline's information hierarchy readable in narrow windows and 256-color terminals. Keep the default UI usable without an icon font.
- Cancel session loading when there are unsaved edits to preserve drafts and window layout. Support `Esc` in LSP hovers and keep the large-file indicator and renamed files identifiable in narrow windows.

<a name="v02-exit-criteria"></a>

### Exit Criteria

- Load the C++ parser and queries without `tree-sitter-cli` in the editing environment. Check real C/C++ worktrees, including an out-of-tree compilation database, completion capabilities registered before the first LSP `initialize` request and completion verified after initialization, formatter filename discovery, and saving without formatting. [Toolchain requirements](PRD.md#toolchains)
- Verify single ownership, inactive Tier-2 flags, no global `PATH` mutation, and no implicit native downloads for completion or enhanced diff. Measure cold and warm startup, the first picker, and the first language action separately. [Plugin matrix](PRD.md#plugin-matrix)

The [v0.2 validation record](../specs/002-v02-editor/quickstart.md) separates offline, PTY / OSC 52, live language and timing evidence for all three versions. Build parsers explicitly with `scripts/parsers.lua`. Ordinary startup downloads no native components.

<a name="v03"></a>

## v0.3 — Reading and Navigating Code

<a name="v03-deliverables"></a>

### Deliverables

- Make shortcuts discoverable and keep native navigation available. Make LSP-first `gd` configurable. Show current-line diagnostics and require explicit completion confirmation.
- Carry search modes and filters into replacement previews and search history. Export to Quickfix only on request.
- Offer recent projects and separate opt-in session snapshots. Group external change alerts and review conflicting drafts one at a time.
- Open a read-only project tree or document outline on demand. Offer floating and pinned views, compact or full outlines, bounded source previews, grouped references, call hierarchy exploration and return to the last branch.
- Keep installation reversible and startup offline. The external catalog, `--tools` and standalone clients are out of scope. Keep existing locks during the transition. Evaluate removing Aerial only after validating the outline and documenting migration.
- Refine the responsive welcome artwork and three-level statusline. Preserve readable mode colors in 256-color terminals and offer four optional Nerd Font styles while keeping the default UI usable without an icon font.

<a name="v03-exit-criteria"></a>

### Exit Criteria

- Check file and directory startup, optional mappings, unsaved drafts, fold restoration, sidebar exclusion from sessions and cancellation of stale requests. Verify C/C++ navigation with and without a ready language server.
- Confirm that temporary file visits preserve saved layouts, replacement previews leave files untouched and conflict review never overwrites drafts without confirmation.
- Measure startup, first preview, outline reopening and large-file navigation including keystrokes just after first redraw. Check long lines and the 40-column layout for visible preview targets and distinguishable same-name conflicts. Verify that switching projects keeps hidden files from the previous project out of new snapshots. Report offline tests, direct and tmux PTY checks, real SSH, and live language servers separately. [Verification policy](PRD.md#req-ops-03)

<a name="v10"></a>

## v1.0 — Language Coverage, Platform Qualification, and Stable Contracts

<a name="v10-deliverables"></a>

### Deliverables

- Qualify C/C++, Go, Lua, Python, Markdown, Rust, Shell, and YAML/JSON/TOML. Verify project-aware bindings and single diagnostic ownership.
- Publish a cross-platform and glibc qualification matrix for verified Linux and macOS targets. Cover compatible Linux prebuilts and source-built Neovim on older-glibc targets.
- Calibrate startup and SSH byte budgets, add `devon.nvim` upgrade regression checks, and stabilize the `install.sh`, `lua/azalea/local.lua`, and `lua/azalea/ui/` contracts.

<a name="v10-exit-criteria"></a>

### Exit Criteria

- Record reproducible startup and SSH measurements with the Neovim build, runner, cache conditions, and terminal scenario. Compare startup with `nvim --clean` and budget the SSH bytes for representative operations. [Verification policy](PRD.md#req-ops-03)
- On qualified targets, verify locked installation and restore, actual language tooling, and the relevant PTY scenarios. Recheck stable tree IDs, pane rebinding on resize, multilingual table byte ranges, prompt completion, and statusline escaping before upgrading `devon.nvim`. Report unavailable versions or environments with reasons. [Base UI](PRD.md#base-ui)

<a name="future"></a>

## Future — Extended Platforms and Catalog Entries

<a name="future-deliverables"></a>

### Deliverables

- Qualify additional platforms and evaluate catalog entries such as `vim-dadbod-ui`, `kulala.nvim`, and AI CLI bridges.
- Evaluate Neovim `ui2` when it is no longer experimental.

<a name="future-exit-criteria"></a>

### Exit Criteria

- Apply the same compatibility, locked install, restore, and frontend isolation criteria to newly supported targets and entries. Evaluate `ui2` against the Base UI and SSH budgets before any default change. [Product requirements](PRD.md)
