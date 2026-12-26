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
  - Sets buffer-local `vim.b[buf].azalea_largefile = true`, preserves editing permissions (`modifiable`/`readonly` unchanged), filetype, available highlighting, and folds while applying concrete v0.1 deferrals (skipping yank-highlight autocmds on that buffer, disabling window-local `cursorline` and decorative matchparen redraws while keeping search/folds active) and exposing `vim.b[buf].azalea_largefile` for v0.2 consumers (`gitsigns`, LSP inlay hints, `nvim-lint`, `treesitter-context`).
- **Explicit plain-text reading (`:AzaleaPlainRead[!] [file]`)**:
  - When invoked without `[file]` and without `!` on a buffer with unsaved modifications (`vim.bo.modified == true`), refuses cleanly with an actionable error so unsaved edits are never silently discarded; `:AzaleaPlainRead!` permits forced reload.
  - Opens the target file (or reloads current file) as searchable, copyable, unfolded text (`foldenable = false`), with syntax/highlighting and background decorations disabled and `readonly = true` (`modifiable = false`).
  - Records `vim.b[buf].azalea_plain_read = true` and snapshots affected window-local options (such as `foldenable`) per window so switching a window to another buffer or opening a second window never leaks `nofoldenable` onto normal buffers.
  - **Ordinary `:edit` restoration**: Reopening a writable file with ordinary `:edit` (without `:AzaleaPlainRead`) clears `vim.b[buf].azalea_plain_read` and explicitly restores **both buffer and window options** — `modifiable = true`, `readonly = false` (per filesystem writability), buffer filetype/syntax re-detection, and window-local `foldenable` across every window showing the buffer.
- **Yank highlights**. Skip `TextYankPost` highlighting in both reading modes. Prefer `vim.hl.hl_op()` when available and fall back to `vim.hl.on_yank()`.
- **Matching brackets**. Suppress decorative `MatchParen` in both reading modes while preserving native `%` motion. Ordinary buffers retain their matching highlights, including after a normal reload below the thresholds. Check both the Neovim 0.12 Vimscript and 0.13 Lua implementations.

## 3. Built-in Guards, Root, Session & Terminal (`lua/azalea/core/`)

- **Guarded Undotree (`<leader>uu`)**: Checks `vim.bo.buftype == ""`, `vim.bo.modifiable == true`, and `vim.bo.readonly == false` FIRST.
  - On any read-only or special buffer: refuses with a clear notification, executes neither `:packadd nvim.undotree` nor `:Undotree`, and leaves `modified` and undo state unchanged.
  - On a normal writable buffer: executes `:packadd nvim.undotree` (idempotent) **followed by** `:Undotree` so the native undo tree window actually opens/toggles.
- **Root Resolver (`lua/azalea/core/root.lua`, `:AzaleaRoot`)**: Resolves nearest ancestor `.git` marker (supporting both directories and linked-worktree `.git` files) -> deepest attached LSP workspace containing the buffer -> window-local `getcwd()`. Canonicalize the result as for [project keys](local-config-schema.md#1-loading--validation-semantics-requireazaleaconfig). Capture this root from the initiating buffer and window before a command changes context. Resolve runtime Git and each requested tool via `toolchains.resolve(name, { root = canonical_root })`. On a broken explicit binding, report the failing path and stop that operation without substituting a binary.
- **Thin Sessions (`lua/azalea/core/sessions.lua`, `<leader>ss` / `<leader>sl`)**: Explicit save/load via `:mksession!` stored under `vim.fn.stdpath("state") .. "/azalea/sessions/<root-hash>.vim"`; zero auto-restore on startup. Before executing `:mksession!`, invokes `devon.close_all()` (when `package.loaded["devon"]` is loaded) and aborts on cleanup failure so owned `nofile` Devon panes are never persisted as empty windows, and sets curated `sessionoptions` excluding `blank` and `terminal` (`buffers,curdir,folds,help,tabpages,winsize,winpos`).
- **Single Reusable Terminal (`lua/azalea/core/terminal.lua`, `<leader>tt`, FR-010)**: Maintains **one single reusable named terminal buffer** across the entire Neovim session (reused across tabpages, not duplicated per tab):
  - If the terminal buffer is currently shown in a window of the current tabpage: hides/closes that window while keeping the shell job and buffer alive.
  - If the terminal buffer is alive (hidden or displayed in another tabpage): opens a bottom split in the current tabpage attached to that **exact same terminal buffer**.
  - If the terminal job exited or buffer was wiped: creates one fresh terminal buffer cleanly.
- **Keymap Single-Ownership & Clean-Install Navigation**:
  - `mini.surround`: `gs` prefix (`gsa`, `gsd`, `gsr`, `gsf`, `gsF`, `gsh`, `gsn`).
  - `mini.bufremove`: `<leader>bd` (prompts before discarding modified buffers, preserves window splits).
  - `which-key.nvim`: `triggers = {}`, manual `<leader>?` only.
  - `flash.nvim`: Normal `<leader>j` only (`modes.char.enabled = false`, `modes.search.enabled = false`; `s`/`S`/`/`/`f`/`F`/`t`/`T`/`;`/`,` remain untouched). On Neovim 0.13+, use `searchpos()` to find both ends of matches for this jump because the locked `v2.1.0` searcher reads the removed private symbol `search_match_lines`. Preserve the default search direction and wrapping across visible and off-screen hits. Respect `ignorecase` and `smartcase` and return UTF-8 byte positions through the start of the last matched character. Keep the default Flash matcher on 0.12.
  - `fzf-lua`: `<leader>ff` (files), `<leader>fg` (live grep), `<leader>fb` (buffers), `<leader>fs` (symbols), with cwd and the exact `fzf`, `rg` and `fd` paths selected for the initiating root on each invocation.
  - **Deterministic v0.1 `<leader>fs` symbol picker**:
    1. If current buffer has an attached LSP client supporting `textDocument/documentSymbol`: call `fzf-lua.lsp_document_symbols()`.
    2. Else if **BOTH** `pcall(vim.treesitter.get_parser, buf)` returns a valid parser (`parser ~= nil`) **AND** `pcall(vim.treesitter.query.get, parser:lang(), "locals")` returns `(true, non_nil)` (guarding against both missing `locals` queries on bundled Neovim `0.12.0`/`0.12.6` Lua/C/Markdown/Vim parsers AND malformed custom queries): call `fzf-lua.treesitter()`.
    3. Else (clean v0.1 installs on bundled-parser buffers lacking `locals` queries, such as Lua, AND unparsed buffers without v0.2 LSP/parsers): call deterministic fallback `fzf-lua.blines({ prompt = "Symbols (buffer fallback)> " })` without silent return or v0.2 dependencies.
  - `oil.nvim`: `lazy = false`, `-` opens parent directory, first-launch `nvim .` opens `oil://` buffer (`filetype == "oil"`).
  - `grug-far.nvim`: `<leader>sr` / `:GrugFar`, with cwd set to the initiating root and the exact binary from `toolchains.resolve("rg", { root = canonical_root })` on each invocation.

## 4. Passive Health Diagnostics (`lua/azalea/health.lua`, `:checkhealth azalea`)

**Source context.** Neovim runs the check inside a newly created `health://` buffer, before setting its filetype. Register a lightweight `BufNew` listener at startup (T032). When the new buffer differs from the current one, capture the current buffer ID, window ID and window-local cwd in a buffer-local variable on `ev.buf`. At check entry, read that report buffer's snapshot and resolve the canonical root once using the original buffer for repository and attached workspace lookup and the captured cwd for fallback. Pass `{ root = canonical_root }` to every tool resolution, including the Git used for checkout probes. For a rerun from a health report, carry forward its source snapshot. If the source is unavailable, label the report as host-only and omit project checks. Never infer a project from the report window or reuse an unrelated last project.

**Passive, concurrent probes.** Start zero daemons and measure the entire check from entry with `vim.uv.hrtime()`. The probe cutoff is `start + 4,600 ms`, leaving 400 ms within the `5,000 ms` hard deadline for cleanup and rendering.

1. Launch independent read-only probes concurrently with `vim.system(cmd, { text = true }, on_exit)`. Probe the selected `fzf`, `rg`, `fd` and `git` with `--version`. When Git resolves, also run that binary with `-C <dir> rev-parse HEAD` for each present foundation checkout. Never block on `handle:wait()`.
2. Immediately before each spawn, record the monotonic launch time. Skip and report a probe if at most 150 ms remains before cutoff. Otherwise use absolute deadlines `term_at = min(launch + 1,800 ms, cutoff - 150 ms)` and `kill_at = term_at + 150 ms`. Arm independent per-probe timers with `vim.uv.new_timer()` against those deadlines. Recompute the remaining delay at each arm. Send `SIGTERM` at `term_at` and `SIGKILL` at `kill_at` if the direct child still runs. Deliver overdue signals immediately without adding another grace period. This schedules escalation within 1,950 ms of launch and by the global cutoff, inside the 2,000 ms direct-child budget.
3. Pump callbacks with a bounded `vim.wait` using only the time remaining to cutoff. On exit, including interruption, kill any still-running direct child before stopping and closing its timers. Stop waiting for descendant-held pipes at cutoff. Mark skipped, timed-out or incomplete results explicitly and warn about incomplete probes. Freeze the report at cutoff or earlier completion. Ignore later callbacks for reporting and never let them mutate a subsequent check. The report budget covers cleanup and rendering, independent of descendant lifetime.

**Report timing.** In tests, start the clock before issuing `:checkhealth azalea`. Wait for the current report to finish within the same 5,000 ms budget, including asynchronous rendering on Neovim 0.13.0. Check the actual results even when the report contains errors. A timeout must fail the test.

- **Reported Checks**:
  1. Neovim version (`>= 0.12.0` required; highlights reference `0.12.6`) and API compatibility.
  2. Local configuration (`lua/azalea/local.lua`, strictly anchored to `stdpath("config")`) load state (absent vs loaded vs syntax/runtime error) and every `config.diagnostics` warning/error.
  3. Terminal truecolor & SSH clipboard mode (`copy-only` vs `bidirectional`), `mouse == ""`, `vim.o.winborder == ""`, and `vim._core.ui2` disabled. Leave `winborder` unset to preserve the locked `lazy.nvim` `v11.17.5` backdrop and optional Tier-3 `leetcode.nvim` layouts. Devon sets every float border explicitly. [Base UI contract](base-ui-api.md#1-module-surface-requireazaleaui)
  4. Check all nine v0.1 foundation components under `stdpath("data") .. "/lazy/"`, including Catppuccin even when its spec is disabled. Verify checkout presence, the actual Git `HEAD` against the shipped read-only lock, and readable, syntax-valid entry files (use `loadfile` for Lua without executing them). Never activate interactive plugins.
     - Missing checkouts (`missing`), unreadable or invalid entries and SHA mismatches (`sha-mismatch`) are errors even for disabled foundation specs. If Git is unavailable or a probe fails to return a usable SHA, report the revision as `unverified` with the cause. Never claim a verified pin or `lazy-ready` for that checkout.
     - Report activation separately. `loaded` describes an active component, `lazy-ready` a verified deferred component and `intentionally-inactive` an explicitly disabled provider (informational). Inactivity never suppresses a verification failure. Unselected later-release entries are outside the nine required checkouts and may be absent.
  5. Report each [resolution result](local-config-schema.md#4-executable-resolution-precedence-luaazaleacoretoolchainslua) for `fzf`, `rg`, `fd` and `git`, including source context, selected path, managed tier and available version. Report missing or broken required bindings and `fzf < 0.36.0` as `ERROR`. Confirm global `vim.env.PATH` is unchanged.
  6. `TMPDIR` writability and available disk/inode sanity.
  7. Base UI readiness reported with the unique `Base UI:` line prefix. Use the shared capability check available from T016. Inspect the initialized modules and adapter registrations passively, without opening widgets, running setup, or changing progress. The full five-component readiness gate applies once the Phase 6 bridge is wired.
     - `Base UI: devon.nvim` validates Devon using the exact shared `ui.REQUIRED_DEVON_API_LEVEL` and `ui.REQUIRED_DEVON_FEATURES` list (`ui.check_devon()`), reporting `api_level` on the `Base UI: devon.nvim` line itself.
     - `Base UI: mini.input` checks the Core global `vim.ui.input` adapter (reports `INFO Base UI: mini.input (disabled by host options)` when `register_ui_input == false`).
     - `Base UI: fzf-lua vim.ui.select` checks the Core global selection adapter (reports `INFO Base UI: fzf-lua vim.ui.select (disabled by host options)` when `register_ui_select == false`).
     - `Base UI: devon table` checks `type(devon.table.new) == "function"` after confirming `devon.table` exists.
     - `Base UI: devon status` passively checks the Devon status API (`type(devon.status) == "function"`) and verifies the `mini.statusline` segment wiring passes `{ escape_statusline = true }` without mutating Devon's progress state. Runtime `"50% done"` escaping is verified in `tests/ui_spec.lua`.

     Pass the literal `INFO Base UI:` prefix to `vim.health.info()` for disabled adapters. With default adapters require five distinct `OK Base UI:` lines. Only for an explicitly disabled adapter, substitute its corresponding disabled `INFO` line and still require `OK` for every other component. Match each required success by its exact component prefix immediately after `OK Base UI:` (never matching tokens appearing inside another component's `OK Base UI:` line, e.g., `OK Base UI: devon status (devon.nvim api_level=1)` MUST NOT satisfy `Base UI: devon.nvim`). Reject any `WARNING Base UI:` or `ERROR Base UI:` line. A verified checkout can coexist with a readiness warning for an incompatible Devon API or a missing required feature.
