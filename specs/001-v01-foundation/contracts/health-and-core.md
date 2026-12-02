# Contract: Native Editor Core & Health Diagnostics (`lua/azalea/core/`, `lua/azalea/health.lua`)

**Feature**: [spec.md](../spec.md) | **Research**: [research.md](../research.md)

## 1. SSH & Clipboard Contract (`lua/azalea/core/ssh.lua`)

- `vim.o.mouse = ""` and `unnamedplus` unset (`vim.o.clipboard = ""`).
- Install the OSC 52 provider **before** the first clipboard probe so ordinary `yy`/`p` use internal registers only and emit zero OSC 52 sequences.
- **Default copy-only mode (`features.osc52_bidirectional == false`)**:
  - `"+y` / `"+Y` (and `"*y`) emit OSC 52 copy bytes to the terminal and cache a deep copy of `{ lines, regtype }` per register (`+` / `*`), preserving trailing empty lines and exact regtype (`v`, `V`, or `b` / `\22`).
  - `"+p` / `"+P` read directly from the session cache and emit **zero** OSC 52 query sequences (`?`).
- **Opt-in bidirectional mode (`features.osc52_bidirectional == true`)**: enables OSC 52 paste query provider explicitly.

## 2. Large-File Tier & Plain-Text Reading (`lua/azalea/core/largefile.lua`)

- **Automatic tier** (thresholds from `config.largefile`, default `1048576` bytes / `25000` lines, inclusive `>=`):
  - `BufReadPre`: inspects regular-file byte size via `vim.uv.fs_stat()`.
  - `BufReadPost`: inspects `vim.api.nvim_buf_line_count(ev.buf)`.
  - Sets buffer-local `vim.b[buf].azalea_largefile = true`, preserves editing permissions (`modifiable`/`readonly` unchanged), filetype, available highlighting, and folds while deferring auxiliary decorations and animations.
- **Explicit plain-text reading (`:AzaleaPlainRead [file]`)**:
  - Opens the target file (or reloads current file) as searchable, copyable, unfolded text (`foldenable = false`), with syntax/highlighting and background decorations disabled and `readonly = true` (`modifiable = false`).
  - Records `vim.b[buf].azalea_plain_read = true` and snapshots affected window-local options (such as `foldenable`) per window so switching a window to another buffer or opening a second window never leaks `nofoldenable` onto normal buffers.
  - **Ordinary `:edit` restoration**: Reopening a writable file with ordinary `:edit` (without `:AzaleaPlainRead`) clears `vim.b[buf].azalea_plain_read` and explicitly restores **both buffer and window options** — `modifiable = true`, `readonly = false` (per filesystem writability), buffer filetype/syntax re-detection, and window-local `foldenable` across every window showing the buffer.

## 3. Built-in Guards, Root, Session & Terminal (`lua/azalea/core/`)

- **Guarded Undotree (`<leader>uu`)**: Checks `vim.bo.buftype == ""`, `vim.bo.modifiable == true`, and `vim.bo.readonly == false` FIRST.
  - On any read-only or special buffer: refuses with a clear notification, executes neither `:packadd nvim.undotree` nor `:Undotree`, and leaves `modified` and undo state unchanged.
  - On a normal writable buffer: executes `:packadd nvim.undotree` (idempotent) **followed by** `:Undotree` so the native undo tree window actually opens/toggles.
- **Root Resolver (`lua/azalea/core/root.lua`, `:AzaleaRoot`)**: Resolves nearest ancestor `.git` marker (supporting both directories and linked-worktree `.git` files) -> deepest attached LSP workspace containing the buffer -> window-local `getcwd()`.
- **Thin Sessions (`lua/azalea/core/sessions.lua`, `<leader>ss` / `<leader>sl`)**: Explicit save/load via `:mksession!` stored under `vim.fn.stdpath("state") .. "/azalea/sessions/<root-hash>.vim"`; zero auto-restore on startup.
- **Single Reusable Terminal (`lua/azalea/core/terminal.lua`, `<leader>tt`, FR-010)**: Maintains **one single reusable named terminal buffer** across the entire Neovim session (reused across tabpages, not duplicated per tab):
  - If the terminal buffer is currently shown in a window of the current tabpage: hides/closes that window while keeping the shell job and buffer alive.
  - If the terminal buffer is alive (hidden or displayed in another tabpage): opens a bottom split in the current tabpage attached to that **exact same terminal buffer**.
  - If the terminal job exited or buffer was wiped: creates one fresh terminal buffer cleanly.
- **Keymap Single-Ownership & Clean-Install Navigation**:
  - `mini.surround`: `gs` prefix (`gsa`, `gsd`, `gsr`, `gsf`, `gsF`, `gsh`, `gsn`).
  - `mini.bufremove`: `<leader>bd` (prompts before discarding modified buffers, preserves window splits).
  - `which-key.nvim`: `triggers = {}`, manual `<leader>?` only.
  - `flash.nvim`: Normal `<leader>j` only (`modes.char.enabled = false`, `modes.search.enabled = false`; `s`/`S`/`/`/`f`/`F`/`t`/`T`/`;`/`,` remain untouched).
  - `fzf-lua`: `<leader>ff` (files), `<leader>fg` (live grep), `<leader>fb` (buffers), `<leader>fs` (symbols), cwd anchored to `root.resolve()`, using exact binaries resolved via `toolchains.resolve()` (`fzf`, `rg`, `fd`).
  - **Deterministic v0.1 `<leader>fs` symbol picker**:
    1. If current buffer has an attached LSP client supporting `textDocument/documentSymbol`: call `fzf-lua.lsp_document_symbols()`.
    2. Else if **BOTH** `pcall(vim.treesitter.get_parser, buf)` returns a valid parser (`parser ~= nil`) **AND** `vim.treesitter.query.get(parser:lang(), "locals") ~= nil` (required by pinned `fzf-lua.treesitter`; bundled Neovim `0.12.0`/`0.12.6` Lua/C/Markdown/Vim parsers do NOT ship `locals` queries): call `fzf-lua.treesitter()`.
    3. Else (clean v0.1 installs on bundled-parser buffers lacking `locals` queries, such as Lua, AND unparsed buffers without v0.2 LSP/parsers): call deterministic fallback `fzf-lua.blines({ prompt = "Symbols (buffer fallback)> " })` without silent return or v0.2 dependencies.
  - `oil.nvim`: `lazy = false`, `-` opens parent directory, first-launch `nvim .` opens `oil://` buffer (`filetype == "oil"`).
  - `grug-far.nvim`: `<leader>sr` / `:GrugFar`, cwd anchored to `root.resolve()`, using exact `rg` binary resolved via `toolchains.resolve("rg")`.

## 4. Passive Health Diagnostics (`lua/azalea/health.lua`, `:checkhealth azalea`)

- **Passive, Concurrent, Escalation-Timed & Strictly Deadline-Bounded**:
  - Starts **0** background daemons.
  - Establishes a single monotonic budget on entry: `start_ns = vim.uv.hrtime()`, `probe_cutoff_ns = start_ns + 4600 * 1e6`, `hard_deadline_ns = start_ns + 5000 * 1e6` (reserving `400 ms` inside the `5,000 ms` overall limit for termination, reaping, and report rendering).
  - Launches independent read-only subprocess probes (`fzf`, `rg`, `fd`, `git` version checks and `git -C <dir> rev-parse HEAD` across the 9 foundation checkouts) concurrently via `vim.system(cmd, { text = true }, on_exit)` — **without** letting blocking `handle:wait()` overshoot the deadline.
  - Attaches an **independent escalation timer** (`vim.uv.new_timer()`) per probe: sends `handle:kill("sigterm")` at `min(1800 ms, remaining_to_cutoff)` and escalates to `handle:kill("sigkill")` `150 ms` later if still alive (guaranteeing even a `SIGTERM`-ignoring child terminates and is reaped strictly within `<= 2,000 ms` per probe and `<= 5,000 ms` overall).
  - Pumps completion with a single bounded `vim.wait(remaining_ms, all_done_and_reaped, 10)`, closes every timer handle on exit, and reports any timed-out probe passively via `health.warn`/`health.error` with zero surviving child processes.
- **Reported Checks**:
  1. Neovim version (`>= 0.12.0` required; highlights reference `0.12.6`) and API compatibility.
  2. Local configuration (`lua/azalea/local.lua`) load state (absent vs loaded vs syntax/runtime error) and every `config.diagnostics` warning/error.
  3. Terminal truecolor & SSH clipboard mode (`copy-only` vs `bidirectional`), `mouse == ""`, `vim.o.winborder == ""`, and `vim._core.ui2` disabled. Leave `winborder` unset to preserve the locked `lazy.nvim` `v11.17.5` backdrop and optional Tier-3 `leetcode.nvim` layouts. Devon sets every float border explicitly. [Base UI contract](base-ui-api.md#1-module-surface-requireazaleaui)
  4. All 9 v0.1 foundation components under `stdpath("data") .. "/lazy/"`: checkout presence, actual Git `HEAD` SHA compared against read-only `lazy-lock.json`, and **passive status classification** without activating interactive plugins in the user's live session:
     - `loaded` (active in `lazy.nvim` runtime),
     - `lazy-ready` (checkout & pinned SHA verified, entry file verified readable/syntax-valid on disk via `loadfile` without running interactive setup),
     - `intentionally-inactive` (e.g., `catppuccin` when user explicitly selects a non-Catppuccin colorscheme, plus unselected Tier-2/Tier-3 and future-release entries — reported via `health.info`, never as errors),
     - `missing` / `sha-mismatch` (reported via `health.error` with actionable fix).
  5. Resolved external executables (`fzf`, `rg`, `fd`, `git`) using the exact shared `toolchains.resolve()` results — reporting `source` (`project`, `toolchains`, `host_path`), `managed_tier = "not_provisioned_in_v0.1"`, explicit `ERROR` on any broken project/host override (never masked by `PATH`), and confirming global `vim.env.PATH` was not mutated.
  6. `TMPDIR` writability and available disk/inode sanity.
  7. Base UI readiness reported with the unique `Base UI:` line prefix. Inspect the initialized modules and adapter registrations passively, without opening widgets, running setup, or changing progress.
     - `Base UI: devon.nvim` validates Devon using the exact shared `ui.REQUIRED_DEVON_API_LEVEL` and `ui.REQUIRED_DEVON_FEATURES` list (`ui.check_devon()`), reporting `api_level` on the `Base UI: devon.nvim` line itself.
     - `Base UI: mini.input` checks the Core global `vim.ui.input` adapter.
     - `Base UI: fzf-lua vim.ui.select` checks the Core global selection adapter.
     - `Base UI: devon table` checks the Devon table API.
     - `Base UI: devon status` checks the Devon status API and its `%` escaping at the `mini.statusline` boundary.

     Readiness verification MUST match each entry by its exact component prefix immediately after `OK Base UI:` (never matching tokens appearing inside another component's `OK Base UI:` line, e.g., `OK Base UI: devon status (devon.nvim api_level=1)` MUST NOT satisfy `Base UI: devon.nvim`) and MUST reject any `WARNING Base UI:` or `ERROR Base UI:` line. A verified checkout can coexist with a readiness warning for an incompatible Devon API or a missing required feature.
