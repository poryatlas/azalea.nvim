# Implementation Plan: Azalea v0.1 Foundation

**Branch**: `feat/v0.1-core` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/001-v01-foundation/spec.md`

## Summary

Deliver the `v0.1` baseline of Azalea on Neovim `>= 0.12.0` with `0.12.6` as the reference. The reversible POSIX installer provisions nine foundation repositories from read-only `lazy-lock.json`. The native editor core provides keyboard-only SSH with copy-only OSC 52, large-file and explicit plain-text reading with buffer/window restoration, guarded undo history, explicit sessions, a single reusable terminal split, project and executable resolution, and passive deadline-bounded health checks. Core editing and navigation use the five Core `mini.nvim` modules, RGB-gated `catppuccin-mocha`, `which-key`, `flash`, `fzf-lua`, `oil`, and `grug-far`. Base UI uses standalone `poryatlas/devon.nvim` for native console controls, with a thin `lua/azalea/ui/` bridge for host theme setup, global prompts, and statusline progress. [Research](research.md) · [Data model](data-model.md) · [Base UI contract](contracts/base-ui-api.md)

## Technical Context

**Language/Version**: Lua (Neovim LuaJIT runtime, **Neovim >= 0.12.0** API floor, **0.12.6** reference target, **0.13.0** compatibility target) + POSIX `sh` (`install.sh`, `tests/run.sh`, `tests/install_spec.sh`) + Python 3 (`tests/pty_osc52_spec.py` PTY harness)

**Primary Dependencies** — Standalone `folke/lazy.nvim` (`v11.17.5`), `nvim-mini/mini.nvim` (`v0.18.0` peeled commit, 5 Core modules), `poryatlas/devon.nvim` ([`v0.2.1`](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson), `api_level = 2` with level 1 compatibility), `folke/which-key.nvim` (`v3.17.0`), `catppuccin/nvim` (`v2.0.0`), `folke/flash.nvim` (`v2.1.0`), `ibhagwan/fzf-lua`, `stevearc/oil.nvim` (`v2.16.0`), and `MagicDuck/grug-far.nvim` (`1.6.80`). Host binaries are `git` (`>= 2.17`), `flock`, `fzf` (`>= 0.36.0`), `rg`, and `fd`. Verification uses `stylua 2.1.0`, `unshare`, `timeout`, `tmux`, and optional `strace`. [Nine pinned revisions](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson)

**Storage**: Plain local files under standard XDG directories — config (`$XDG_CONFIG_HOME/$A`), locked plugin repos (`$XDG_DATA_HOME/$A/lazy/<name>`), preserved live state (`$XDG_STATE_HOME/$A/{undo,shada,azalea/sessions}`), external checksummed timestamped backups (`${AZALEA_BACKUP_ROOT:-$XDG_STATE_HOME/azalea-backups}/<id>`), fixed host-local per-user kernel-released lock files (`/tmp/azalea-locks-uid-<uid>/<sha256>.lock`, stable inodes, zero env indirection), and gitignored `lua/azalea/local.lua`

**Testing** — Every offline editor suite uses `unshare -rn`, a disposable `NVIM_APPNAME` and fresh XDG roots. Run assertions after `VimEnter`, including with `-u NONE`. Use only verified local mirrors during tests. Keep any networked cache preparation explicit and separate. Offline headless Lua contract tests (`tests/core_spec.lua`, `tests/ui_spec.lua`, and `tests/fixtures/standalone_console.lua` with only pinned Devon and again inside Azalea), POSIX installer & failure-injection tests (`tests/install_spec.sh` with `--plugin-cache` offline mirrors and `GIT_BIN` for Git `2.17` & `2.50`), direct and tmux PTY tests for OSC 52, resize and terminal prompts (`tests/pty_osc52_spec.py`), and traced startup, Oil and health smoke tests (`tests/smoke.sh`) run on all three versions. The [validation guide](quickstart.md) covers the additional compatibility target for release preparation.

**Target Platform**: Linux x86-64 hosts (including older-glibc Linux servers such as glibc 2.32 via executable-first probe and source-built Neovim); macOS and additional targets qualified in `v1.0`

**Project Type** — Native-first Neovim configuration, Base UI host bridge (`lua/azalea/ui/`), and POSIX installation/recovery script (`install.sh`)

**Performance Goals** — Ordinary startup performs zero network I/O. Report the median and p95 refresh time for a 500-row, two-column multilingual Devon table on each endpoint as a baseline. Timing is diagnostic, while row correctness is a release gate. Passive `:checkhealth azalea` uses independent `SIGTERM` to `SIGKILL` escalation timers for a `2,000 ms` per-probe cap and a `5,000 ms` overall monotonic deadline including `400 ms` reserved for teardown and reporting. The large-file tier activates at `>= 1 MiB` or `>= 25,000 lines`. [Toolkit performance expectations](../../docs/UI_TOOLKIT_DESIGN.md)

**Constraints** — Use standalone `lazy.nvim` with zero distribution inheritance and keep `plenary.nvim` and `nui.nvim` exclusive to Tier 3. Keep the shipped `lazy-lock.json` read-only and global `PATH` intact. Never invoke `nvim --headless "+Lazy! sync" +qa`. Leave global `vim.o.winborder` unset at `""`. Scope buffer-local autocmds with `buffer` alone and let Devon manage layout resize handlers. Startup and health checks start zero daemons. Preflight placement before running write-free probes with `NVIM_LOG_FILE=/dev/null` and disjoint disposable `XDG_*` roots.

**Scale/Scope** — `v0.1` provisions 9 of the 16 Core repositories. `v0.2` adds the remaining 7 Core and 12 Tier-2 repositories plus 4 same-repo `mini.nvim` modules. `v0.3` adds 4 Tier-3 catalog repositories, for 32 unique Git repositories across all tiers.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle / Gate | Pre-Design Status | Post-Design Status | Verification Basis |
| --- | --- | --- | --- |
| **I. Native-First 0.12+ & Zero Distro Inheritance** | PASS | PASS | Standalone `lazy.nvim` bootstrapped from `lua/azalea/lazy.lua` outside `lua/azalea/plugins/` (`install.missing = false`, `checker.enabled = false`), keyboard-only SSH (`mouse = ""`, copy-only OSC 52), `autoformat = false`, `ui2` off, `buffer`-only spelling on buffer-local autocmds, and REQ-TOOL-01 executable resolution precedence (`projects` -> `toolchains` -> managed artifact [unprovisioned in v0.1] -> read-only host `PATH` without mutating `vim.env.PATH`, shared across post-lock installer Phase B, health, and pickers) ([research.md](research.md#d5-neovim-0120-vs-0126-api-compatibility-resize-plain-read--colorscheme-rules), [contracts/local-config-schema.md](contracts/local-config-schema.md)). |
| **II. Reversible POSIX Provisioning & Immutable Lock** | PASS | PASS | Pure-POSIX backup-path parsing & nearest-ancestor canonicalization, `TMPDIR`/workdir placement preflight, independent minimal-tool `--restore` (no `nvim`/`git`/lockfile dependency), two-layer POSIX-compatible `/tmp/azalea-locks-uid-<uid>/` locking (`flock -n -o -E 5` outer hierarchical chain with zero FDs leaked to probes/private staging + `flock -n -F -E 5` `.mut.lock` live-mutation guard), post-lock Phase B host-level tool validation (incl. `fzf >= 0.36.0`) + two-pass copy-mode verification, format-v1 checksummed backups with full working-tree + mode + protected `.git` `published.tsv`, `parents.tsv`, & closed single-source `swap.tsv` recovery table, Git < 2.19 `clone --no-checkout`, zero `+Lazy! sync` ([data-model.md §2.5](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine), [contracts/installer-cli.md](contracts/installer-cli.md)). |
| **III. Curated 3-Tier Matrix & Single Ownership** | PASS | PASS | 32 repositories across the three tiers. Check all 9 v0.1 Core checkouts at startup. Both `plenary.nvim` and `nui.nvim` are exclusive to Tier 3, and external tools own their credentials. Tier-2/Tier-3 flags default to `false` and stay inert in v0.1. Preserve single-owner keymaps, the shared `<leader>tt` terminal, and the deterministic `<leader>fs` fallback. [Core contract](contracts/health-and-core.md) |
| **IV. Portable Base UI & Multilingual Correctness** | PASS | PASS | Devon provides native layout and pane rebinding, stable-ID trees, multilingual byte-range tables, bounded logs, and safe prompt completion. The host bridge checks `devon.api_level` and `devon.has(...)`, configures Devon once, registers Core `mini.input` and `fzf-lua` with `{ no_hide = true }`, and displays Devon progress with `%` escaping. Global `winborder` stays unset. The fixture runs with Devon alone and inside Azalea. [Base UI contract](contracts/base-ui-api.md) |
| **V. Decoupled External-Tool Catalog & Trust Boundaries** | PASS | PASS | Zero Tier-3 coupling in Core; `tools.*` parsed as default-off data only; `:checkhealth azalea` runs concurrent probes with independent escalation timers and reserved reaping margin inside a `5,000 ms` monotonic deadline (`<= 2,000 ms`/probe even on `SIGTERM`-ignoring children), passive component status (`loaded`/`lazy-ready`/`intentionally-inactive`), and 0 daemons ([contracts/health-and-core.md](contracts/health-and-core.md)). |
| **VI. Tiered Verification & Clean-Room Hygiene** | PASS | PASS | Separate Offline Headless (`0.12.0`, `0.12.6` and `0.13.0`, `timeout` + `unshare -rn` + `--cmd` pre-`init.lua` IP hooks + `-c` drained post-`VimEnter` assertions + explicit `strace -f` availability reporting), PTY/OSC 52 + resize and terminal prompt checks, and Live (explicitly unavailable in v0.1) reporting; StyLua `2.1.0` + per-file `sh -n` + clean-room CI gates with explicit Slice 1–4 runner and tool provisioning ([quickstart.md](quickstart.md)). |

**Gate Outcome** — The design covers the six principles. Each delivery slice must meet the [quality gates](../../.specify/memory/constitution.md#development-workflow--quality-gates) and record its verification results. T004 originally used Devon `v0.1.0`. [Research D1](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson) records the upgrade to `v0.2.1` and how to verify its tag.

## Project Structure

### Documentation (this feature)

```text
specs/001-v01-foundation/
├── plan.md                         # This implementation plan
├── research.md                     # Phase 0 decisions & resolved edge cases
├── data-model.md                   # Entities, schemas, backup format & installer state machine
├── quickstart.md                   # End-to-end tiered validation guide
├── checklists/
│   └── requirements.md             # Spec quality checklist (16/16 passing)
├── contracts/
│   ├── installer-cli.md            # POSIX install.sh CLI, flock locks, preflight & swap contract
│   ├── base-ui-api.md              # lua/azalea/ui/ & standalone client contract
│   ├── local-config-schema.md      # lua/azalea/local.lua schema, validation units & REQ-TOOL-01 resolver
│   └── health-and-core.md          # Core editor modules & escalation-timed :checkhealth azalea
└── tasks.md                        # Phase 2 output (created by /speckit-tasks)
```

### Source Code (repository root)

```text
azalea.nvim/
├── stylua.toml                     # Spaces, width 2, Unix LF, column_width 120
├── lazy-lock.json                  # Read-only shipped lock (9 v0.1 foundation SHAs)
├── install.sh                      # POSIX installer (--check, --install, --symlink, --restore)
├── init.lua                        # Minimal entry (Slice 2): 0.12 check, leader, config, core, lazy, ui
├── lua/azalea/
│   ├── plugin_manifest.lua         # Pure-data repo identity table (outside plugins/)
│   ├── lazy.lua                    # Standalone lazy.nvim bootstrap + 9-checkout check (outside plugins/)
│   ├── config.lua                  # Defaults + existence-checked local.lua loader & validation units
│   ├── health.lua                  # :checkhealth azalea (passive, 5s monotonic deadline + escalation timers)
│   ├── core/
│   │   ├── init.lua                # Deterministic core loader
│   │   ├── options.lua             # Native 0.12 options (mouse="", diffopt, leave winborder unset)
│   │   ├── keymaps.lua             # Core mappings + modifiable-only <leader>uu (:packadd + :Undotree)
│   │   ├── autocmds.lua            # Yank highlight, resize, RGB colorscheme gate
│   │   ├── ssh.lua                 # Copy-only OSC 52 + session (lines, regtype) cache
│   │   ├── largefile.lua           # 1 MiB / 25,000-line tier + :AzaleaPlainRead with :edit restoration
│   │   ├── root.lua                # Nearest .git (incl. worktree) -> LSP workspace -> cwd
│   │   ├── sessions.lua            # Explicit :mksession wrapper under state/azalea/sessions
│   │   ├── terminal.lua            # Single reusable named bottom split :terminal across all tabs
│   │   └── toolchains.lua          # REQ-TOOL-01 resolver: projects -> toolchains -> managed -> host PATH
│   ├── ui/
│   │   ├── init.lua                # Devon capability checks, one-time setup, global adapters, status and notify
│   │   └── theme.lua               # Devon* links for catppuccin-mocha and default, icons, border and help key
│   └── plugins/                    # Pure plugin spec modules ONLY (no init.lua / bootstrap)
│       ├── ui.lua                  # catppuccin, mini.nvim (5 modules), devon.nvim, which-key
│       └── navigation.lua          # fzf-lua (no_hide=true, <leader>fs parser+locals fallback), oil.nvim, grug-far, flash (<leader>j)
└── tests/
    ├── run.sh                      # Minimal --unit runner in Slice 1; extended in Slices 3–4 to full offline orchestrator
    ├── core_spec.lua               # Config units, core options, Undotree, largefile/plain-read, single terminal, root, OSC 52, toolchains, SIGTERM-ignoring health timeout
    ├── health_report.lua           # Shared completion check and 5,000 ms deadline for health, UI and smoke tests
    ├── ui_spec.lua                 # Devon pane rebind, stable IDs, byte ranges, prompt/E565, confirmation, MRU progress, global adapters
    ├── install_spec.sh             # Copy/symlink/restore, write-free --check, hierarchical flock (exact-leaf, nested ancestor/descendant, sibling, SIGKILL staging vs live-mv), restore-TMPDIR preflight, confirmed-acquisition swap (absent-removal, symlink-recreation, install pre-rename & restore staging/between/post-rename/cleanup retry, markerless-dir preservation), .gitignore/.git conflicts, cross-fs, Git 2.17/2.50
    ├── pty_osc52_spec.py           # Direct PTY & tmux OSC 52 copy/paste/no-query + resize and terminal prompt tests
    └── fixtures/
        └── standalone_console.lua  # Same Devon client fixture in a clean process and inside Azalea
```

**Structure Decision**: Single-project native Neovim configuration layout (`init.lua` + `lua/azalea/` + root POSIX `install.sh` + `tests/`), keeping both `lua/azalea/plugin_manifest.lua` and `lua/azalea/lazy.lua` one level above `lua/azalea/plugins/` so `lazy.nvim`'s spec importer only sees pure spec modules (`ui.lua`, `navigation.lua`).

### Delivery Slices & CI Sequencing

The four implementation slices below record the original two-version rollout. [Release preparation](../../docs/V0.1_RELEASE.md) extends every CI suite to Neovim `0.13.0` alongside `0.12.0` and `0.12.6`, including the direct and tmux terminal prompt regression.

1. **Slice 1 (Phases 1–2) — Metadata, Config, Core Foundation, Baseline Specs, `--unit` Runner & Slice 1 CI Gate**: Delivers `stylua.toml`, `lua/azalea/plugin_manifest.lua`, `lazy-lock.json` (nine revisions from D1), `lua/azalea/config.lua`, `lua/azalea/core/{init,options,root,toolchains}.lua`, `lua/azalea/lazy.lua`, baseline `lua/azalea/plugins/{ui,navigation}.lua`, `tests/core_spec.lua` (`AZALEA_TEST_SUITE=unit`), minimal `tests/run.sh` (`--unit` mode runnable unprovisioned on Neovim `0.12.0` & `0.12.6`), and dual-endpoint `sh tests/run.sh --unit` wired into `.github/workflows/ci.yml` so Slice 1 CI enforces its behavioral gate. Top-level `init.lua` is intentionally deferred so CI does not boot an unprovisioned data directory.
2. **Slice 2 (Phase 3 / US1 🎯 MVP) — Entry Point, Base UI Bootstrap, Reversible Installer, CI Startup Gate & Offline Installer Suite**: Updates `.github/workflows/ci.yml` (`fzf >= 0.36.0`, `rg`, `fd` shim on `PATH` before network isolation, `flock`, plus hardened startup-only `--cmd`/`-c`/`timeout`/`strace -f -s 0` smoke), delivers `lua/azalea/ui/init.lua` bootstrap (including shared `ui.REQUIRED_DEVON_API_LEVEL`, `ui.REQUIRED_DEVON_FEATURES`, and `ui.check_devon()`), complete POSIX `install.sh` (two-layer `flock -o` / `-F` locking, minimal-dependency `--restore`, mode-specific copy vs symlink Phase B & Pass 2 profile rules), top-level `init.lua` (landed after CI prereqs, UI bootstrap, and `install.sh`), and `tests/install_spec.sh` (using a two-phase offline mirror flow: online pre-fetch or read-only bundle populates and verifies the 9 real pinned commits in `--plugin-cache` BEFORE entering `unshare -rn`, reserving synthetic mirrors for fault injection, with `GIT_BIN` support for Git `2.17` & `2.50`). Slice 2 produces the first full two-version pin qualification and offline startup evidence across all 9 repositories on Neovim `0.12.0` and `0.12.6`.
3. **Slice 3 (Phases 4–7 / US2–US5) — Full Core, Passive Health, Navigation, Base UI & Personalization**: Delivers `lua/azalea/core/{ssh,largefile,keymaps,autocmds,sessions,terminal}.lua`, `lua/azalea/health.lua`, full `lua/azalea/plugins/{navigation,ui}.lua`, the `lua/azalea/ui/{theme,init}.lua` Devon host bridge, `tests/core_spec.lua` (`--core` mode), `tests/ui_spec.lua` (`--ui` mode), `tests/run.sh`, and dual-endpoint `tests/pty_osc52_spec.py` (OSC 52 + PTY console resize on `0.12.0` & `0.12.6`). The `--standalone` mode runs `tests/fixtures/standalone_console.lua` inside `-u NONE -i NONE --noplugin` with empty `XDG_*` roots, Azalea absent from `runtimepath`, and only locked Devon and the fixture loaded. The `--ui` suite runs the same fixture inside Azalea.
4. **Slice 4 (Phase 8 / Polish) — Full Orchestrator, CI Suite Wiring, Bilingual Parity & Tiered Sign-Off**: Finalizes full orchestrated `tests/run.sh` (`--unit`, `--core`, `--ui`, `--standalone`, `--install` with shared `--plugin-cache` mirror), wires `tests/run.sh` + dual-endpoint `tests/pty_osc52_spec.py` + Oil & health smoke checks into `.github/workflows/ci.yml`, updates all four bilingual pairs (`README*`, `docs/PRD*`, `docs/ROADMAP*`, `CONTRIBUTING*`), verifies `specify integration status` (`OK`), and completes full tiered validation per [quickstart.md](quickstart.md).

## Complexity Tracking

No exceptions to the constitution are planned.
