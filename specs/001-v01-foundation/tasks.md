# Tasks: Azalea v0.1 Foundation

**Input**: Design documents from `specs/001-v01-foundation/`

**Prerequisites**: [plan.md](plan.md) (required), [spec.md](spec.md) (required), [research.md](research.md), [data-model.md](data-model.md), [quickstart.md](quickstart.md), [contracts/](contracts/installer-cli.md)

**Tests**: Explicitly required by [spec.md](spec.md) (`SC-001`–`SC-007`), [constitution.md](../../.specify/memory/constitution.md) (Principle VI), [plan.md](plan.md), and [quickstart.md](quickstart.md) across Neovim `0.12.0` and `0.12.6` in the original implementation. [Release preparation](../../docs/V0.1_RELEASE.md) adds `0.13.0` compatibility checks. Within each user story phase, contract and integration tests are authored FIRST (expected to fail before implementation), followed by implementation tasks and a passing verification checkpoint.

**Isolation for all test tasks** — Use a fresh disposable `NVIM_APPNAME` and XDG roots for each case, with network isolation (`unshare -rn`) at the runner boundary or inherited from its caller. Run editor assertions after `VimEnter`, even with `-u NONE`. Only an explicit, separate preparation step may fetch real pins. Verify the nine local mirrors in `AZALEA_PLUGIN_CACHE` before provisioning. Never fetch from an offline test. [Validation guide](quickstart.md#1-prerequisites--explicit-endpoint-variables)

**Organization** — 60 completed tasks across ten phases. The first eight phases cover T001–T050. Phases 9 and 10 add T051–T060. User stories `US1`–`US5` appear in priority order with independent verification checkpoints. Top-level `init.lua` lands in Phase 3 after the CI prerequisites, Base UI bootstrap, and `install.sh`. [Four-slice delivery order](plan.md#delivery-slices--ci-sequencing)

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel with same-batch tasks (distinct files, zero dependency on incomplete tasks in that batch; see `Parallel Opportunities` for wave boundaries)
- **[Story]**: User story label (`[US1]`–`[US5]`) for user story phases only; omitted in Setup, Foundational, and Polish phases
- All repository paths are relative to the repository root (`azalea.nvim/`)

---

## Phase 1: Setup (Shared Infrastructure — Slice 1 Start)

**Purpose**: Establish formatting rules and the multi-mode offline test runner skeleton (`--unit`, `--core`, `--ui`, `--standalone`, `--install`) so every phase has an explicit, isolated invocation target.

- [X] T001 [P] Create StyLua formatting configuration (2-space indentation, Unix LF, `column_width = 120`) in `stylua.toml` per [plan.md](plan.md#source-code-repository-root)
- [X] T002 [P] Create the isolated offline test runner skeleton in `tests/run.sh` supporting `NVIM_BIN` / `GIT_BIN` selection and explicit mode dispatch (`--unit` launching unprovisioned `AZALEA_TEST_SUITE=unit` in `tests/core_spec.lua` under `-u NONE -i NONE --noplugin` with the repository root prepended to `runtimepath`; `--core` launching provisioned `AZALEA_TEST_SUITE=core` in `tests/core_spec.lua`) per [plan.md](plan.md#delivery-slices--ci-sequencing)

---

## Phase 2: Foundational (Blocking Prerequisites — Slice 1 Core Foundation)

**Purpose**: Build single-source plugin metadata, immutable lock pins, configuration loading, root/toolchain resolution, standalone `lazy.nvim` bootstrap, baseline plugin specs, and unprovisioned `--unit` tests. Top-level `init.lua` stays deferred until Phase 3 so CI runs StyLua and `loadfile` across `0.12.0` and `0.12.6` without booting an unprovisioned data directory.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

**Lock input** — [Research D1](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson) tracks the current nine pins. T004 and T013 below record the original Slice 1 baseline with Devon `v0.1.0`. See the [Devon `v0.2.1` review](../../docs/V0.1_RELEASE.md#devon) for the subsequent lock change.

- [X] T003 [P] Create the pure-data manifest in `lua/azalea/plugin_manifest.lua` with `PluginManifestEntry.name` (unique path component matching `^[A-Za-z0-9._-]+$` excluding `.` and `..`), `PluginManifestEntry.repo`, `PluginManifestEntry.tier`, `PluginManifestEntry.release`, `PluginManifestEntry.branch`, and `PluginManifestEntry.feature_flag`. Include `devon.nvim` (`poryatlas/devon.nvim`, `main`, `core`, `v0.1`). [Data model](data-model.md#11-pluginmanifestentry-luaazaleaplugin_manifestlua) · [Research D2](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins)
- [X] T004 [P] Create `lazy-lock.json` with all nine required `LockfileEntry.branch` and `LockfileEntry.commit` values. Use the nine branch and commit pairs in D1, including `devon.nvim` on `main` at `edddb3b8d8ca78729a8a92ef063f3004d76e8c21` (`v0.1.0`). [Data model](data-model.md#12-lockfileentry-lazy-lockjson) · [Research D1](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson)
- [X] T005 [P] Implement local configuration defaults, strictly config-root-anchored `local.lua` existence check (`vim.uv.fs_stat` + `loadfile`, never scanning unrelated `&runtimepath`), `projects` root key expansion/canonicalization (`vim.fn.expand` + `fs_realpath` / `vim.fs.normalize`), `projects[root].toolchains` validation, and container/atomic validation units in `lua/azalea/config.lua` implementing `LocalOverrideConfig.colorscheme`, `LocalOverrideConfig.icon_style`, `LocalOverrideConfig.autoformat`, `LocalOverrideConfig.largefile`, `LocalOverrideConfig.features`, `LocalOverrideConfig.tools`, `LocalOverrideConfig.toolchains`, and `LocalOverrideConfig.projects` per [data-model.md](data-model.md#3-local-override-profile-localoverrideconfig--executable-resolution) and [contracts/local-config-schema.md](contracts/local-config-schema.md#1-loading--validation-semantics-requireazaleaconfig)
- [X] T006 [P] Implement inspectable project root resolver (`:AzaleaRoot`: nearest `.git` directory or linked-worktree file -> deepest attached LSP workspace -> window-local `getcwd()`) in `lua/azalea/core/root.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore)
- [X] T007 [P] Implement native Neovim `0.12.0`–`0.12.6` baseline editor options (`mouse = ""`, `clipboard = ""`, `ui2` disabled, native `diffopt`, curated `sessionoptions` excluding `blank` and `terminal`) in `lua/azalea/core/options.lua`. Leave `vim.o.winborder` unset at its default `""`. [Research D5](research.md#d5-neovim-0120-vs-0126-api-compatibility-resize-plain-read--colorscheme-rules)
- [X] T008 Implement REQ-TOOL-01 executable resolver (`projects[canonical_root].toolchains[name]` -> `toolchains[name]` -> verified managed tier [`not_provisioned_in_v0.1`] -> read-only host `PATH`, halting on broken explicit bindings without mutating `vim.env.PATH`, using host scope for nil or omitted `opts.root` and requiring an explicit canonical root from runtime consumers and `fzf >= 0.36.0` version validation helper) in `lua/azalea/core/toolchains.lua` implementing `ExecutableResolutionResult.name`, `ExecutableResolutionResult.status`, `ExecutableResolutionResult.source`, `ExecutableResolutionResult.path`, `ExecutableResolutionResult.managed_tier`, and `ExecutableResolutionResult.error` per [data-model.md](data-model.md#31-executableresolutionresult-luaazaleacoretoolchainslua) and [contracts/local-config-schema.md](contracts/local-config-schema.md#4-executable-resolution-precedence-luaazaleacoretoolchainslua) (depends on T005, T006)
- [X] T009 Implement deterministic core module loader (loading `options`, `root`, `toolchains`, and safely loading additional core submodules added in Phase 4) in `lua/azalea/core/init.lua` (depends on T006, T007, T008)
- [X] T010 [P] Register baseline UI plugin specs for `catppuccin` (with explicit `lazy = true` so low-color terminals never eagerly load it), `mini.nvim` (5 Core modules), `devon.nvim`, and `which-key.nvim` from `plugin_manifest.lua` in `lua/azalea/plugins/ui.lua`. Devon's pin comes from T004. Reserve `devon.setup()` for the host bridge. (Batch 2, depends on T003, T005) [Research D2](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins)
- [X] T011 [P] Create baseline navigation-tier plugin spec registrations (`fzf-lua`, `oil.nvim`, `grug-far.nvim`, `flash.nvim`) referencing `plugin_manifest.lua` in `lua/azalea/plugins/navigation.lua` per [research.md](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins) (Batch 2; depends on T003, T005, T008)
- [X] T012 Implement standalone `lazy.nvim` bootstrap outside `lua/azalea/plugins/` in `lua/azalea/lazy.lua`: check presence of all 9 required v0.1 checkouts under `stdpath("data") .. "/lazy/"` AND cheap runtime entry-file presence (`lazy.nvim/lua/lazy/init.lua` plus a readable `lua/`/`plugin/`/`colors/` entry for each checkout so hollow directories cannot slip past to a raw `require("lazy")` error); when any checkout or entry is missing, set `vim.g.azalea_provisioned = false`, emit one actionable error naming missing path(s) and `sh install.sh --install`, perform zero network I/O, and return `false` so callers skip plugin-dependent setup cleanly; when all 9 pass, set `vim.g.azalea_provisioned = true`, invoke `lazy.setup` with `install.missing = false`, `checker.enabled = false`, and explicit imports of `azalea.plugins.ui` and `azalea.plugins.navigation`, and return `true` per [research.md](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins) (depends on T003, T010, T011)
- [X] T013 Author unprovisioned `AZALEA_TEST_SUITE=unit` tests in `tests/core_spec.lua` covering `plugin_manifest.lua` (incl. single-component `name` validation) + `lazy-lock.json` alignment, `config.lua` (strict config-root `local.lua` anchoring ignoring unrelated `runtimepath` files, `projects` key canonicalization & `projects[root].toolchains`, container/atomic/runtime-error validation units), `root.lua` worktree resolution, deepest matching workspace with stubbed clients and window-local cwd fallback, `toolchains.lua` host scope with nil or omitted root vs two explicit project roots, precedence, broken-override halt & `fzf >= 0.36.0` version parsing, and `lazy.lua` missing/hollow-checkout single error & `vim.g.azalea_provisioned == false` return (including missing on-demand checkout); wire dual-endpoint `sh tests/run.sh --unit` (`0.12.0` & `0.12.6`) into `.github/workflows/ci.yml` and verify it passes on both endpoints (depends on T002, T004, T009, T012)

**Checkpoint (Slice 1 Gate)**: Foundational modules and unprovisioned unit tests pass `stylua --check .`, CI `loadfile` syntax validation, and CI-wired `NVIM_BIN=... sh tests/run.sh --unit` on both `0.12.0` and `0.12.6` with `init.lua` still deferred.

---

## Phase 3: User Story 1 - Safe, Reversible Installation and Offline-Ready Launch (Priority: P1) 🎯 MVP

**Goal**: Deliver the reversible POSIX installer (`install.sh`), top-level `init.lua`, Base UI bootstrap shell, CI prerequisite provisioning + startup-only IP observer, and self-contained offline installer contract suite (`tests/install_spec.sh`) so users can safely run `--check`, mode-accurate copy/symlink `--install`, `--restore <id>`, and zero-network post-`VimEnter` launches on Neovim `0.12.0` and `0.12.6`.

**Independent Test**: Run `sh tests/install_spec.sh` (using preverified `--plugin-cache` mirrors and synthetic fault injection under `unshare -rn`) and `sh install.sh --check` / `--install` / `--install --symlink` / `--restore <id>` on disposable XDG roots, verifying: write-free `--check`, distinct installed-copy vs `--source` `local.lua` profiles in BOTH copy and symlink modes (including booting the published symlink), all `SC-002` failure injections, hierarchical locks & `SIGKILL` staging vs live-`mv` behavior, multi-destination & last-destination restore conflict preflight, all `install` and `restore` swap recovery boundaries, unprovisioned `init.lua` launch through `VimEnter` producing exactly one actionable diagnostic, and hardened `--cmd` + `-c` + `timeout` + `strace -f -s 0` zero-IP offline startup on both `0.12.0` and `0.12.6`.

### Tests for User Story 1 (Author First — Expected to Fail Before Implementation)

- [X] T014 [US1] Author the offline installer and startup contract suite in `tests/install_spec.sh` for both supported Neovim versions with selectable Git 2.17 and 2.50. Use verified local mirrors for the nine real pins and synthetic repositories only for injected faults. Exercise all [SC-002 failures](spec.md#success-criteria-mandatory) with the [documented exit codes](contracts/installer-cli.md#2-exit-codes--diagnostics) and these cases.
  - Verify `--check` and `--check --symlink` leave initially absent XDG roots absent. Distinguish a valid installed `rg` from a broken source binding. Reject `fzf < 0.36.0` with exit 2. Verify both installation modes and profiles, including the prior-copy archival notice, a real boot through the published symlink, and drift of either the installed copy profile or linked source between passes (exit 3 before backup). Reject archive/profile drift during backup with exit 4 and no publication.
  - Exercise mixed absent parents, files, populated directories, relative and dangling links, tabs and trailing newlines, cross-filesystem staging, and unsafe temporary-directory placement. Verify archived permission changes fail preflight. Restore with Git and Neovim absent, a broken `--nvim` selection and missing or corrupted source metadata.
  - Under `dash`, exercise both lock layers across nine plugin leaves, equal and nested destinations (including config vs plugin), disjoint siblings with a shared initially absent ancestor, simultaneous pruning and installation, and different environments. Inject `SIGKILL` during private staging and while a live mutation child owns its guard.
  - Check every transition in [data-model.md §2.5](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine), including partial multi-destination publication, unused reservations, failed `mkdir`, a valid marker before `acquired`, markerless empty or nonempty containers, swaps interrupted around either rename, rollback and cleanup retries. Verify parent receipts, missing receipts, replaced parents, additions parity, and preservation of changed `W/old` with actionable ID and path guidance.
  - Check last-destination conflicts before any restore mutation. Preserve compatible config additions. Distinguish benign Git index refresh and equivalent ref packing from a changed mode, ignored file, new branch/tag/stash, Git config edit or unexpected plugin file (exit 4).
  - Boot real `init.lua` through `VimEnter` with a missing or hollow on-demand checkout. Require one actionable diagnostic and no secondary errors. [Installer validation](quickstart.md#3-installer-readiness-staged-copysymlink--restore-validation)

### Implementation for User Story 1 (Slice 2 Entry, CI Startup Gate & Reversible Installer)

- [X] T015 [P] [US1] Update `.github/workflows/ci.yml` to verify/provision `fzf` (`>= 0.36.0`), `rg` (`ripgrep`), `fd` (`fd-find` with an executable `fd` shim exported on `PATH` before entering `unshare -rn`), and `flock`, provide verified `--plugin-cache` objects via explicit preparation before offline isolation, AND upgrade CI's post-`VimEnter` startup-only smoke check on Neovim `0.12.0` and `0.12.6` to use the hardened `--cmd` IP-operation observer (`_G.__azalea_smoke_pre_ran == true`) + `-c` drained `VimEnter` assertions verifying `vim.g.azalea_provisioned == true` + `timeout` exit-status check + `strace -f -s 0` sockaddr check (with space-safe env `dofile(...)` and `VERIFIED`/`UNAVAILABLE` printed only after marker & stderr pass) per [plan.md](plan.md#delivery-slices--ci-sequencing) and [quickstart.md](quickstart.md#4-network-isolated-post-vimenter-startup-oil--health-smoke-both-endpoints) (Impl Batch 1)
- [X] T016 [P] [US1] Create `lua/azalea/ui/init.lua` bootstrap exposing the single shared compatibility contract (`ui.REQUIRED_DEVON_API_LEVEL = 1`, `ui.REQUIRED_DEVON_FEATURES` with the nine keys in the linked contract, `ui.check_devon(devon?)`) and idempotent `ui.setup(opts?)` shell so Phase 4 health (`T032`) and Phase 6 full bridge (`T041`) share one source. (Impl Batch 1) [Base UI contract](contracts/base-ui-api.md#1-module-surface-requireazaleaui)
- [X] T017 [P] [US1] Implement `install.sh` CLI argument parsing (`--check`, `--install`, `--symlink`, `--restore <id>`, `--nvim`, `--git` [installer-scoped], `--source`, `--backup-root`, `--plugin-cache`), exit codes `0`–`5`, pure-POSIX format-v1 percent-encoding + sentinel `readlink` helpers, nearest-existing-ancestor canonicalization, `TMPDIR`/exclusive-workdir placement & overlap preflight, write-free Phase A probes (for `--check`/`--install` only; skipped by `--restore`), and two-layer POSIX-compatible `/tmp/azalea-locks-uid-<uid>/` locking (`flock -n -o -E 5` outer hierarchical chain + Layer 2 `flock -n -F -E 5` `.mut.lock` live-mutation guard) in `install.sh` per [contracts/installer-cli.md](contracts/installer-cli.md) and [data-model.md §2.5](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine) (Impl Batch 1; depends on T003, T004)
- [X] T018 [US1] Implement `install.sh` post-lock live overlap recheck, mode-specific profile handling (copy mode: existing Azalea copy recognition & locked `$XDG_CONFIG_HOME/$A/lua/azalea/local.lua` snapshot excluding `--source`, recheck installed identity and profile presence and bytes before backup; symlink mode: `--source/lua/azalea/local.lua` or defaults, compare source snapshots before each pass, backup and publication, emitting an explicit notice when a prior copy's `local.lua` is archived and deactivated, never mutating `--source` or `lazy-lock.json`), Phase B host-level (`root = nil`) `toolchains.resolve` validation (incl. `fzf >= 0.36.0`, also read-only in `--check` respecting `--symlink`), Git < 2.19 `clone --no-checkout` + `checkout --detach` private `$WORKDIR` staging with `--plugin-cache` & `--git`/`GIT_BIN` support, and two-pass staging verification (Pass 1 clean defaults exercising all 9 foundation components + Pass 2 booting exact copy replacement or staged symlink target) in `install.sh` per [contracts/installer-cli.md](contracts/installer-cli.md#1-command-interface) and [research.md](research.md#d3-reversible-posix-installer-preflight-ordering-kernel-released-locks--recoverable-swaps) (depends on T008, T017)
- [X] T019 [US1] Implement checksummed backups and guarded same-filesystem publication in `install.sh` (depends on T018). Serialize [data-model.md §2.2](data-model.md#22-backupdestinationrecord-manifesttsv-rows) fields `BackupDestinationRecord.order`, `BackupDestinationRecord.role`, `BackupDestinationRecord.target_path`, `BackupDestinationRecord.prior_kind`, `BackupDestinationRecord.prior_link_target`, `BackupDestinationRecord.archive_relpath`, `BackupDestinationRecord.archive_sha256`. Record [data-model.md §2.3](data-model.md#23-createdparentrecord-parentstsv-rows) fields `CreatedParentRecord.order`, `CreatedParentRecord.dir_path` and keep creation receipts. Build the Git-independent inventory from [data-model.md §2.4](data-model.md#24-publishedentryrecord-publishedtsv-rows) fields `PublishedEntryRecord.role`, `PublishedEntryRecord.dest_path`, `PublishedEntryRecord.published_kind`, `PublishedEntryRecord.rel_path`, `PublishedEntryRecord.entry_kind`, `PublishedEntryRecord.expected_digest_or_target`. Reject special files. Verify archived modes, contents, the copy profile against the Phase B snapshot, and `checksums.sha256` before marking the backup ready. Coordinate parent creation and pruning across sibling installs. Use the shared [data-model.md §2.5](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine) journal fields `SwapRecord.order`, `SwapRecord.target_path`, `SwapRecord.W`, `SwapRecord.op`, `SwapRecord.nonce`, `SwapRecord.phase`. Revalidate old and replacement entries before ordered cleanup.
- [X] T020 [US1] Implement independent `install.sh` `--restore <id>` pipeline (requiring only the recovery tools in the installer contract — zero `nvim`/`git`/lockfile dependency): pure-POSIX zero-temp-file `ParseBackupPathsReadOnly` before `TMPDIR`/workdir placement, two-layer `flock -o`/`-F` locking over backup + recorded leaves + plugin parent, post-lock backup revalidation (`status` in `{ready, restoring}` & `checksums.sha256`), full working-tree + mode + protected `.git` preflight (preserving compatible additions strictly for `role=config` `prior_kind=dir`), and the complete closed recovery state-transition table, `W/old` post-move verification, ordered teardown, and `parents.tsv` empty-only `rmdir` pruning with matching creation receipts per [data-model.md §2.5](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine) and [contracts/installer-cli.md](contracts/installer-cli.md#3-non-negotiable-invariants) (depends on T019)
- [X] T021 [US1] Create minimal top-level editor entrypoint in `init.lua` enforcing the Neovim `>= 0.12.0` version floor, leader keys, `config.load()`, `core.setup()`, and `local provisioned = require("azalea.lazy").setup()`, calling `require("azalea.ui").setup()` ONLY when `provisioned == true` so an unprovisioned launch emits exactly one actionable diagnostic while keeping the native editor usable (landed after T015, T016, and T020 so every individual commit stays CI-green) per [plan.md](plan.md#source-code-repository-root) (depends on T009, T012, T015, T016, T020)
- [X] T022 [US1] Execute `tests/install_spec.sh` (using real-pin & synthetic `--plugin-cache` mirrors) and hardened startup-only smoke on both Neovim `0.12.0` and `0.12.6` (plus Git `2.17` & `2.50` when available), confirming every US1 contract test transitions to passing and producing Slice 2 two-version 9-pin qualification evidence (depends on T014, T021)

**Checkpoint (Slice 2 / MVP Gate)**: `sh install.sh --check`, copy & symlink `--install`, `--restore <id>`, `sh tests/install_spec.sh`, unprovisioned `init.lua` single-diagnostic launch, and hardened `unshare -rn` post-`VimEnter` startup smoke all pass independently on `0.12.0` and `0.12.6` (Oil and health smoke remain gated at their owning phases).

---

## Phase 4: User Story 2 - Keyboard-Only Remote Editing, Large-File Reading, and Passive Health Diagnostics (Priority: P1)

**Goal**: Deliver the full native-first editor core (copy-only OSC 52 SSH clipboard, tunable large-file tier + `:AzaleaPlainRead` restoration, guarded `nvim.undotree`, explicit sessions, single reusable terminal across tabs) and escalation-timed passive `:checkhealth azalea`, verified via `--core` headless and dual-endpoint PTY tests.

**Independent Test**: Run `NVIM_BIN=... sh tests/run.sh --core` and `NVIM_BIN=... python3 tests/pty_osc52_spec.py` on both Neovim `0.12.0` and `0.12.6` verifying internal vs explicit OSC 52 copy bytes (`v`/`V`/`b`) with cached paste and zero default read queries, inclusive `1 MiB` / `25,000`-line automatic tier plus `:AzaleaPlainRead` + ordinary `:edit` buffer/window restoration and second-window isolation, guarded `<leader>uu` opening `:Undotree` only on modifiable non-readonly normal buffers, single reusable `<leader>tt` buffer across two tabpages, explicit `<leader>ss`/`<leader>sl` sessions, and passive `:checkhealth azalea` checks 1–6 completing within `<= 5,000 ms` (including `SIGTERM`-ignoring probe escalation within `<= 2,000 ms`) with zero daemons started.

### Tests for User Story 2 (Author First — Expected to Fail Before Implementation)

- [X] T023 [P] [US2] Add provisioned `AZALEA_TEST_SUITE=core` US2 contract tests to `tests/core_spec.lua` (kept isolated from `AZALEA_TEST_SUITE=unit`) covering copy-only OSC 52 cache semantics (`v`/`V`/`b`, trailing empty lines, zero default queries, opt-in `osc52_bidirectional`), inclusive `1 MiB` / `25,000`-line largefile thresholds, custom limits, `threshold - 1` controls, retained permissions/filetype/highlighting/folds and concrete v0.1 deferrals, `:AzaleaPlainRead[!]` modified-buffer guard + ordinary `:edit` buffer/window restoration & second-window isolation, guarded `<leader>uu` opening `:Undotree` vs blocking read-only buffers, single reusable `<leader>tt` `bufnr` across two tabs, explicit `<leader>ss`/`<leader>sl` sessions invoking `devon.close_all()` before save and refusing to save on cleanup failure, and `:checkhealth azalea` passive states (including unverified pins with missing Git), source capture from two project windows and repeated checks, late launches (including exactly 150 ms remaining) and callbacks at the cutoff, `fzf >= 0.36.0`, `SIGTERM`-ignoring direct child escalation (`<= 2,000 ms`), and descendant-holding-pipe report deadline (`<= 5,000 ms`, asserting report wall-clock latency separately from descendant reaping) (Tests Batch; depends on T013)
- [X] T024 [P] [US2] Author direct PTY and `tmux` OSC 52 test suite in `tests/pty_osc52_spec.py` verifying zero traffic for ordinary `yy` and `p`, outgoing copy sequences for `v`/`V`/`b` selections, session-cached `"+p`, zero clipboard read queries under default settings, and keyboard-only (`mouse = ""`) operation on both Neovim `0.12.0` and `0.12.6` per [quickstart.md](quickstart.md#5-automated-contract-suite-standalone-client-isolation--dual-endpoint-pty--osc-52) (Tests Batch)

### Implementation for User Story 2

- [X] T025 [P] [US2] Implement copy-only OSC 52 provider (installed before first clipboard probe) with deep-copied per-register (`+`/`*`) `{ lines, regtype }` session cache preserving trailing empty lines and `v`/`V`/`b` selection types, plus opt-in `features.osc52_bidirectional` paste queries in `lua/azalea/core/ssh.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#1-ssh--clipboard-contract-luaazaleacoresshlua) (Impl Batch)
- [X] T026 [P] [US2] Implement tunable inclusive large-file tier (`BufReadPre` `>= largefile.max_bytes`, `BufReadPost` `>= largefile.max_lines`, retaining editability, filetype, highlighting, and folds while applying concrete v0.1 deferrals such as suppressing yank highlight and disabling window `cursorline`/decorative matchparen redraws) and `:AzaleaPlainRead[!] [file]` (refusing no-arg reload on modified buffers unless `!`, read-only unfolded no-syntax/highlight with per-window option snapshots, ordinary `:edit` restoration of `modifiable`/`readonly`/`syntax`/`foldenable`, and second-window isolation, using `buffer` for buffer-local autocmds) in `lua/azalea/core/largefile.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#2-large-file-tier--plain-text-reading-luaazaleacorelargefilelua) (Impl Batch)
- [X] T027 [P] [US2] Implement core keymaps and guarded `<leader>uu` (checking `buftype == ""`, `modifiable == true`, `readonly == false` before executing `:packadd nvim.undotree` followed by `:Undotree`, refusing read-only/special buffers without mutating `modified` or undo state) in `lua/azalea/core/keymaps.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch)
- [X] T028 [P] [US2] Implement core autocmds (yank highlight skipping `vim.b.azalea_largefile`, split equalization on terminal resize, and RGB colorscheme gating hook surface using `buffer`-only on buffer-local autocmds without combining `buffer` and `pattern`) in `lua/azalea/core/autocmds.lua` per [research.md](research.md#d5-neovim-0120-vs-0126-api-compatibility-resize-plain-read--colorscheme-rules) (Impl Batch)
- [X] T029 [P] [US2] Implement explicit project session save/load (`<leader>ss`, `<leader>sl`) via `:mksession!` stored under `vim.fn.stdpath("state") .. "/azalea/sessions/<root-hash>.vim"` with zero auto-restore on startup, invoking `devon.close_all()` before `:mksession!` when `package.loaded["devon"]` is present and aborting on cleanup failure in `lua/azalea/core/sessions.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch; depends on T006)
- [X] T030 [P] [US2] Implement single reusable named bottom split `:terminal` buffer toggled by `<leader>tt` across all tabpages (hiding in current tab while keeping shell alive, re-attaching the exact same `bufnr` across tabs, recreating cleanly after exit/wipe) in `lua/azalea/core/terminal.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch)
- [X] T031 [US2] Wire `ssh`, `largefile`, `keymaps`, `autocmds`, `sessions`, and `terminal` deterministically (installing `ssh` before any clipboard probe) in `lua/azalea/core/init.lua` (depends on T009, T025, T026, T027, T028, T029, T030)
- [X] T032 [US2] Implement passive `:checkhealth azalea` diagnostics in `lua/azalea/health.lua` and register the source-context `BufNew` listener at startup in `lua/azalea/core/init.lua`. Pass the initiating canonical root to tool probes. Use one `5,000 ms` monotonic report budget (`4,600 ms` probe cutoff and `400 ms` teardown margin), concurrent `vim.system` probes with independent `vim.uv.new_timer()` escalation (skip launches with ≤150 ms remaining, `SIGTERM` by `min(launch + 1800 ms, cutoff - 150 ms)`, `SIGKILL` within the next 150 ms, stop waiting at cutoff and ignore late callbacks even when a descendant holds pipes), and separate revision and activation checks for all nine pins (including disabled Catppuccin), reporting `unverified` when no SHA is available. Report shared `toolchains.resolve()` results (`fzf >= 0.36.0`, `managed_tier = "not_provisioned_in_v0.1"`, broken-override `ERROR`), `TMPDIR` writability, disk and inodes, and zero daemons started. Check 7 consumes `ui.check_devon()` from `T016` and reports `Base UI: devon.nvim` (with `api_level`), `Base UI: mini.input` (`INFO` if disabled), `Base UI: fzf-lua vim.ui.select` (`INFO` if disabled), `Base UI: devon table`, and passive `Base UI: devon status` (without mutating progress). (depends on T004, T005, T008, T016, T031) [Health contract](contracts/health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea)

**Checkpoint**: `NVIM_BIN=... sh tests/run.sh --core` (US2 suite, including health checks 1–6, 0 daemons, and `SIGTERM`-ignoring deadline; check 7 Base UI readiness verified at Phase 6) and `NVIM_BIN=... python3 tests/pty_osc52_spec.py` pass on both `0.12.0` and `0.12.6`.

---

## Phase 5: User Story 3 - Fast Project Navigation, Directory Editing, Multi-File Replace, and Screen Jumping (Priority: P2)

**Goal**: Deliver full keyboard-first navigation, first-launch directory editing, root-anchored fuzzy search (including clean-install `<leader>fs` symbol fallback), selective multi-file replace, dedicated `<leader>j` screen jumping, layout-preserving buffer deletion, delimiter surround editing, and manual-only key help.

**Independent Test**: Run `NVIM_BIN=... sh tests/run.sh --core` and Oil first-launch `nvim .` smoke on both `0.12.0` and `0.12.6`, verifying `oil` filetype on first launch, root-anchored `<leader>ff`/`<leader>fg`/`<leader>fb`/`<leader>fs` using `toolchains.resolve(name, { root = canonical_root })` binaries (exercising `<leader>fs` on both a clean Lua buffer lacking `locals` queries and a plain-text buffer), selective `GrugFar` replacement updating a confirmed match while leaving an unconfirmed match intact, `<leader>j` preserving `s`/`S`/`/`/`f`/`F`/`t`/`T`/`;`/`,`, `<leader>bd` preserving splits and prompting on modified buffers, `gs*` surround mappings, and manual-only `which-key` (`triggers = {}`).

### Tests for User Story 3 (Author First — Expected to Fail Before Implementation)

- [X] T033 [US3] Add provisioned US3 navigation contract tests to `tests/core_spec.lua` (`AZALEA_TEST_SUITE=core`) covering first-launch `nvim .` (`oil`), `fzf-lua` & `grug-far` cwd and explicit tool bindings when switching between two projects, selective multi-file `GrugFar` replacement confirming one match is replaced while an unconfirmed match remains untouched, clean-Lua and plain-text `<leader>fs` fallback with a missing parser or absent/malformed `locals` query, `<leader>j` single-owner jump preserving standard motion/search keys, `<leader>bd` split preservation and modified-buffer prompts, `gs` surround mappings, and manual-only `which-key` (`triggers = {}`) on both `0.12.0` and `0.12.6` (depends on T023)

### Implementation for User Story 3

- [X] T034 [P] [US3] Complete navigation plugin specs in `lua/azalea/plugins/navigation.lua`: `oil.nvim` (`lazy = false`, default directory explorer for `nvim .`, `-` parent mapping), `fzf-lua` (`<leader>ff`, `<leader>fg`, `<leader>fb`, `<leader>fs` checking LSP `documentSymbol` -> valid parser AND `pcall(vim.treesitter.query.get, lang, "locals")` returning `(true, non_nil)` -> deterministic `fzf-lua.blines` fallback, anchored to the initiating `root.resolve()` result and passing `{ root = canonical_root }` to `toolchains.resolve()` for `fzf`/`rg`/`fd`), `grug-far.nvim` (`<leader>sr` / `:GrugFar`, anchored to `root.resolve()` with `toolchains.resolve("rg", { root = canonical_root })`), and `flash.nvim` (Normal `<leader>j` only, `modes.char.enabled = false`, `modes.search.enabled = false`) per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch; depends on T011, T033)
- [X] T035 [P] [US3] Complete editing-aid and key-help configurations in `lua/azalea/plugins/ui.lua`: `mini.surround` (`gs` prefix: `gsa`/`gsd`/`gsr`/`gsf`/`gsF`/`gsh`/`gsn`), `mini.bufremove` (`<leader>bd` preserving window splits and prompting on modified buffers), and `which-key.nvim` (`triggers = {}`, manual `<leader>?` only) per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch; depends on T010, T033)

**Checkpoint**: `NVIM_BIN=... sh tests/run.sh --core` (US2 + US3) and Oil first-launch `nvim .` smoke pass on both `0.12.0` and `0.12.6`.

---

## Phase 6: User Story 4 - Shared Base UI for Interactive External-Tool Consoles (Priority: P2)

**Goal** — Complete the two-file Devon host bridge under `lua/azalea/ui/`, integrate global prompts and single-line statusline progress, and verify portable console behavior and Base UI health on Neovim `0.12.0` and `0.12.6`.

**Independent Test** — On both editor versions, run `NVIM_BIN=... sh tests/run.sh --ui`, `NVIM_BIN=... sh tests/run.sh --standalone`, and `NVIM_BIN=... python3 tests/pty_osc52_spec.py`. Verify Devon's native console behavior with and without the Azalea host, the five `OK Base UI:` readiness lines, and terminal reflow with focus in the detail pane or filter prompt.

### Tests & Portable Fixture for User Story 4 (Author First — Expected to Fail Before Implementation)

- [X] T036 [P] [US4] Create `tests/fixtures/standalone_console.lua`. Call `require("devon")` directly, check `devon.api_level` and `devon.has(...)`, and use a two-pane layout with a stable-ID tree, interchangeable multilingual table and bounded log views, a live filter, and a titled confirmation. Use `DevonRowSpec` and `DevonTreeNode` with stable backend IDs and namespaced progress keys. The same fixture runs with Devon's defaults or shares Azalea's theme and progress, with zero Azalea module probes or Devon setup calls by the fixture. (Tests Batch 1) [Devon models](data-model.md#41-devon-models) · [Standalone client contract](contracts/base-ui-api.md#3-portable-standalone-client-contract-clientsnvim)
- [X] T037 [P] [US4] Extend `tests/pty_osc52_spec.py` to exercise Devon layout reflow from wide to narrow and back with focus in the detail pane and the filter prompt. Verify that `on_pane_rebind(name, winid)` tracks rebuilt pane windows and tolerates a hidden pane with `nil` ID, prompt input survives, and reflow leaves no stray borders or errors on both Neovim endpoints. (Tests Batch 1, depends on T024) [Devon console components](contracts/base-ui-api.md#2-devon-console-components)
- [X] T038 [P] [US4] Add `--ui` (`tests/ui_spec.lua`) and `--standalone` to `tests/run.sh`. Run `tests/fixtures/standalone_console.lua` in a network-isolated `-u NONE -i NONE --noplugin` with empty `XDG_*` roots and Azalea absent from `runtimepath`, loading only the locked Devon checkout and fixture. (Tests Batch 1, depends on T002, T004) [Delivery order](plan.md#delivery-slices--ci-sequencing)
- [X] T039 [US4] Author `tests/ui_spec.lua` on both Neovim endpoints. Run the same fixture inside Azalea and verify host styling and progress. Follow the [Base UI contract](contracts/base-ui-api.md) and [health contract](contracts/health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea) (depends on T032, T036).
  - Check stable tree expansion and selection after refresh and resize, `on_pane_rebind`, handler cleanup, `g?` preserving `?`, exact row-ID actions after reorder and UTF-8 byte ranges for ASCII, CJK, combining marks and emoji. Verify search, `yy`, explicit `"+y` and owned vs borrowed buffer teardown. Record median and p95 refresh times over repeated 500-row, two-column table updates for comparison.
  - Require bounded log streaming while `mini.input` waits, focus restoration, and exactly one `fzf-lua` callback with `(nil, nil)` for Escape or `(item, idx)` on selection. Check `devon_prompt` rapid submit (including empty input), Escape, Ctrl-C, owner close and immediate `handle:cancel()` separately. Verify exactly one completion, restored focus, no dropped input and no `E565`. Confirm only on explicit acceptance. Check Cancel by default, cancellation and bound-record loss yield one `done(false)`.
  - Check both icon presets, concurrent progress fallback, one-shot warnings and `nvim_eval_statusline` rendering `"50% done"` without `E539`. Verify idempotent setup and shared `ui.check_devon()` validation, including API level, missing capabilities and `actions`/`buf` without `help`/`yank` feature keys.
  - With defaults require all five component-specific `OK Base UI:` lines, `api_level` on the Devon line, and zero Base UI warnings or errors. Reject misleading reports with an unrelated `OK devon.nvim` or `OK Base UI: devon status (devon.nvim api_level=1)` alongside a Devon warning. Test each disabled adapter in a fresh process setting its flag before first setup. Require no registration, its own `INFO` line and normal readiness for the other components.

### Implementation for User Story 4

- [X] T040 [US4] Implement `lua/azalea/ui/theme.lua` with `AzaleaUiThemeConfig.border` (`"rounded"`), `AzaleaUiThemeConfig.help_key` (`"g?"`), `AzaleaUiThemeConfig.icons` (`{ preset = "ascii" }` by default, `{ preset = "nerd" }` for `"glyph"`, using only the documented slots), and `AzaleaUiThemeConfig.highlights` (`Devon*` semantic links in `table<string, string | table>` format for `catppuccin-mocha` and a readable native `default` fallback). (depends on T005) [Theme model](data-model.md#42-azaleauithemeconfig-luaazaleauithemelua)
- [X] T041 [US4] Complete `lua/azalea/ui/init.lua` (extending `T016`'s `ui.REQUIRED_DEVON_API_LEVEL`, `ui.REQUIRED_DEVON_FEATURES`, and `ui.check_devon()`) with `ui.theme` and [data-model.md §4.3](data-model.md#43-hostuibridgestate-luaazaleauiinitlua) fields `HostUiBridgeState.initialized`, `HostUiBridgeState.register_ui_input`, and `HostUiBridgeState.register_ui_select`. Validate Devon through the shared `ui.check_devon()` contract, call `devon.setup()` once with the theme and `on_status_change` redraw callback, register the default-on Core `mini.input` and `fzf-lua` (`{ no_hide = true }`) adapters, and delegate `ui.notify(...)` and `ui.status(opts?)` to Devon. Preserve the [data-model.md §5](data-model.md#5-status-progress-entry-devonstatusitem) contract for `DevonStatusItem.key`, `DevonStatusItem.text`, `DevonStatusItem.level`, `DevonStatusItem.done`, `DevonStatusItem.status`, `DevonStatusItem.percent`, `DevonStatusItem.title`, `DevonStatusItem.source` and Devon-generated `DevonStatusItem.updated_at` without storing or synthesizing snapshots. Leave global `vim.o.winborder` unset. (depends on T010, T016, T040) [Host bridge contract](contracts/base-ui-api.md#1-module-surface-requireazaleaui)
- [X] T042 [US4] Complete Base UI integration in `lua/azalea/plugins/ui.lua`. Keep the pinned Devon spec loadable, wire the `mini.statusline` segment to `ui.status({ escape_statusline = true })`, and keep global prompt registration and Devon setup in the host bridge. (depends on T035, T041) [Host bridge contract](contracts/base-ui-api.md#1-module-surface-requireazaleaui)

**Checkpoint (Base UI Gate)**: `NVIM_BIN=... sh tests/run.sh --ui` (including `:checkhealth azalea` check 7 `OK` Base UI readiness assertions), `NVIM_BIN=... sh tests/run.sh --standalone` (zero-Azalea `FR-014` isolation), and `NVIM_BIN=... python3 tests/pty_osc52_spec.py` (OSC 52 + PTY resize) all pass on both Neovim `0.12.0` and `0.12.6`.

---

## Phase 7: User Story 5 - Per-Machine Personalization, Safe Appearance Gating, and Scope Boundaries (Priority: P3 — Slice 3 Completion)

**Goal**: Complete per-machine personalization gating (`catppuccin` provider enablement and explicit-load RGB colorscheme application, non-Catppuccin colorschemes applied on both truecolor and low-color terminals, ASCII vs glyph `icon_style`, explicit-only `autoformat = false`, all 17 default-off `features.*` and 3 default-off `tools.*`, and project/host toolchain override verification without `PATH` mutation).

**Independent Test**: Run `NVIM_BIN=... sh tests/run.sh --core` across truecolor and low-color terminals with absent `local.lua`, `colorscheme = "catppuccin-latte"`, `colorscheme = "habamax"` (verifying `catppuccin` spec disabled AND `"habamax"` applied even on low-color terminals with `"default"` fallback only on load error), malformed/mixed-validity `local.lua` (syntax error, nested missing `require`, wrong-type container, partial `cpp_lsp` record), `icon_style = "glyph"`, future Tier-2/Tier-3 switches remaining inert, and explicit host/project executable bindings keeping `vim.env.PATH` unchanged.

### Tests for User Story 5 (Author First — Expected to Fail Before Implementation)

- [X] T043 [US5] Add provisioned US5 personalization & appearance-gating tests to `tests/core_spec.lua` (`AZALEA_TEST_SUITE=core`) verifying on `0.12.0` and `0.12.6`: truecolor vs low-color startup with absent `local.lua`; `catppuccin-latte` keeping provider enabled vs `habamax` disabling `catppuccin` AND applying `habamax` on both truecolor and low-color terminals (falling back to `default` only on scheme error); `icon_style` (`"ascii"` vs `"glyph"`); `autoformat == false` by default with no v0.1 formatting hook even when explicitly enabled; all 17 `features.*` and 3 `tools.*` defaulting to `false` with future switches staying inert; malformed/nested-`require`/wrong-type-container/atomic-`cpp_lsp`/mixed-validity `local.lua` diagnostics; a separate unprovisioned child process skipping `lazy.load` in the colorscheme hook cleanly; and explicit `projects`/`toolchains` bindings preserving `vim.env.PATH` (depends on T033)

### Implementation for User Story 5

- [X] T044 [P] [US5] Implement RGB truecolor-gated colorscheme activation in `lua/azalea/core/autocmds.lua`: guard `require("lazy").load({ plugins = { "catppuccin" } })` on `vim.g.azalea_provisioned == true` so unprovisioned launches emit zero secondary errors; when `colorscheme` is `nil` or matches `^catppuccin`, load `catppuccin` and apply on confirmed truecolor (`VimEnter` or `OptionSet` with `pattern = "termguicolors"`) while keeping `default` on low-color terminals; when `colorscheme` is any other non-empty string (e.g. `"habamax"`), apply the requested scheme on both truecolor and low-color terminals (falling back to `default` only on error) per [contracts/local-config-schema.md](contracts/local-config-schema.md#3-colorscheme-provider-gating-rule) (Impl Batch; depends on T028, T043)
- [X] T045 [P] [US5] Enforce `catppuccin` spec `enabled` gating (`colorscheme == nil` or `^catppuccin`) with explicit `lazy = true`, `mini.icons` `icon_style` (`"ascii"` default vs `"glyph"` opt-in), and inert default-off `features.*` / `tools.*` scope boundaries in `lua/azalea/plugins/ui.lua` per [contracts/local-config-schema.md](contracts/local-config-schema.md#2-canonical-schema--defaults) (Impl Batch; depends on T042, T043)

**Checkpoint (Slice 3 Gate)**: `NVIM_BIN=... sh tests/run.sh --core` passes all US2, US3, and US5 tests on both Neovim `0.12.0` and `0.12.6`, completing Slice 3 (Phases 4–7 / US2–US5).

---

## Phase 8: Polish, Full Orchestration & Cross-Cutting Verification (Slice 4)

**Purpose**: Complete end-to-end test orchestration, wire full automated suites and Oil/health smoke checks into CI, synchronize bilingual documentation, verify constitutional guardrails (including `specify integration status`), and execute full tiered validation per [quickstart.md](quickstart.md).

- [X] T046 Finalize full offline test orchestrator in `tests/run.sh` adding `--install` and default full-suite orchestration (inheriting or establishing network isolation and reusing the verified 9-pin `--plugin-cache` bare mirrors plus synthetic fault-injection repos and executing `--unit`, `--core`, `--ui`, `--standalone`, and `unshare -rn` `tests/install_spec.sh` with `NVIM_BIN` and `GIT_BIN` support) per [plan.md](plan.md#delivery-slices--ci-sequencing) (depends on T022, T038, T039, T044, T045)
- [X] T047 Wire full `tests/run.sh`, dual-endpoint `tests/pty_osc52_spec.py` (`0.12.0` and `0.12.6`), and Oil + `:checkhealth azalea` (including Base UI check 7 assertions) smoke modes, applying the startup IP observer and optional child tracing to first-launch `nvim .` too, into `.github/workflows/ci.yml` per [plan.md](plan.md#delivery-slices--ci-sequencing) and [quickstart.md](quickstart.md#4-network-isolated-post-vimenter-startup-oil--health-smoke-both-endpoints) (depends on T015, T037, T046)
- [X] T048 Update bilingual documentation pairs (`README`, `docs/PRD`, `docs/ROADMAP`, `CONTRIBUTING`, each English and `.zh-CN.md`) in parity so v0.1 implementation status, quickstart commands, and milestone notes match the shipped code per [constitution.md](../../.specify/memory/constitution.md#development-workflow--quality-gates) (depends on T047)
- [X] T049 Run `stylua --check .`, per-file `sh -n` across `install.sh`, `tests/run.sh`, `tests/install_spec.sh`, and `.githooks/*`, both tracked-file checks in `.githooks/pre-commit`, and `git diff --check`. Verify all tracked Markdown and working-tree specs for relative links and anchors, UTF-8, LF and one final newline, and confirm `specify integration status` reports `OK` with zero managed-file collisions. (depends on T048) [Static checks](quickstart.md#2-static--guardrail-checks) · [Constitution](../../.specify/memory/constitution.md#development-workflow--quality-gates)
- [X] T050 Execute full tiered validation (`tests/run.sh`, `tests/install_spec.sh`, `tests/pty_osc52_spec.py`, and smoke checks in `specs/001-v01-foundation/quickstart.md`) on both Neovim `0.12.0` and `0.12.6` (plus Git `2.17` and `2.50` when available) and report Offline Headless, PTY / OSC 52, and Live LSP / External Frontend (unavailable in v0.1) results separately (depends on T049)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: No dependencies — start immediately.
- **Phase 2 (Foundational — Slice 1 Gate)** — Depends on Phase 1. Completion requires T004 with the published Devon release SHA and gates all user stories (`US1`–`US5`). Top-level `init.lua` lands in Phase 3.
- **Phase 3 (`US1`, P1 🎯 MVP — Slice 2 Gate)** — Depends on Phase 2 and provisions the nine completed lock entries. Delivers `tests/install_spec.sh`, CI prerequisites and the startup-only IP observer, the Base UI bootstrap, `install.sh`, and finally `init.lua`.
- **Phase 4 (`US2`, P1)**: Depends on Phase 2 + Phase 3 (`init.lua` for provisioned `--core` and PTY tests) — delivers core modules, passive `:checkhealth azalea`, `--core` tests, and `tests/pty_osc52_spec.py`.
- **Phase 5 (`US3`, P2)**: Depends on Phase 2 + Phase 3 (`init.lua` for first-launch `nvim .`) + Phase 4 (`T023` owning `tests/core_spec.lua` `--core` section) — delivers navigation specs and US3 tests.
- **Phase 6 (`US4`, P2)** — Depends on Phase 2, T016 for the bridge bootstrap, T024 for the PTY harness, T032 for health check 7, and T035 for prior edits in `lua/azalea/plugins/ui.lua`. Delivers the Devon host bridge, standalone console fixture, `--ui` and `--standalone` modes, and PTY resize checks.
- **Phase 7 (`US5`, P3 — Slice 3 Gate)**: Depends on Phase 2 + `T028` (`lua/azalea/core/autocmds.lua`) + `T033` (`tests/core_spec.lua`) + `T042` (`lua/azalea/plugins/ui.lua`) — delivers RGB/low-color colorscheme gating, `icon_style`, and US5 tests, completing Slice 3.
- **Phase 8 (Polish — Slice 4 Gate)**: Depends on all user stories (`US1`–`US5`) completing.

### User Story Dependency Graph

```text
Phase 1 (Setup: stylua.toml, tests/run.sh --unit/--core)
  └── Phase 2 (Foundational — Slice 1: manifest, lock [T004 from D1], config, core, lazy, specs, --unit tests)
        └── Phase 3 [US1 - P1 MVP — Slice 2] (install_spec.sh, CI prereqs+startup smoke, ui/init bootstrap, install.sh, init.lua)
              └── Phase 4 [US2 - P1] (core_spec --core, pty_osc52_spec.py, core/*, health.lua)
                    ├── Phase 5 [US3 - P2] (core_spec US3 [after T023], plugins/navigation.lua, plugins/ui.lua)
                    │     └── Phase 6 [US4 - P2] (Devon fixture and tests T036–T039, theme T040 → host init T041 → plugins/ui.lua T042)
                    │           └── Phase 7 [US5 - P3 — Slice 3 Gate] (core_spec US5 [after T033], autocmds.lua [after T028], plugins/ui.lua [after T042])
                    │                 └── Phase 8 (Polish — Slice 4: full run.sh, CI suite wiring, bilingual docs, specify status, quickstart report)
                    └───────────────────────────────────────────────────────▲
```

### Parallel Opportunities (Explicit Batch Boundaries)

- **Phase 1**: Batch 1 (`T001`, `T002`).
- **Phase 2**:
  - Batch 1 (`T003`, `T004`, `T005`, `T006`, `T007`) — 5 distinct files. All five can start independently using the pins in D1.
  - Batch 2 (`T010`, `T011`) — parallelizable after `T003`, `T005`, and `T008` complete (`plugins/ui.lua` vs `plugins/navigation.lua`).
- **Phase 3 (`US1`)**:
  - Tests first: `T014` (`tests/install_spec.sh`).
  - Impl Batch 1 (`T015`, `T016`, `T017`) — 3 distinct files (`.github/workflows/ci.yml`, `lua/azalea/ui/init.lua`, `install.sh` CLI/Phase A/locks); then `T017` → `T018` → `T019` → `T020` run sequentially on `install.sh`, followed by `T021` (`init.lua`) and `T022` (checkpoint run).
- **Phase 4 (`US2`)**:
  - Tests Batch (`T023`, `T024`) — 2 distinct test files (`tests/core_spec.lua` vs `tests/pty_osc52_spec.py`).
  - Impl Batch (`T025`, `T026`, `T027`, `T028`, `T029`, `T030`) — 6 distinct `lua/azalea/core/*.lua` files before `T031` (`core/init.lua`) and `T032` (`health.lua`).
- **Phase 5 (`US3`)**:
  - Tests first: `T033` (`tests/core_spec.lua`).
  - Impl Batch (`T034`, `T035`) — 2 distinct files (`plugins/navigation.lua` vs `plugins/ui.lua`) after `T033`.
- **Phase 6 (`US4`)**:
  - Tests Batch 1 (`T036`, `T037`, `T038`) — 3 distinct files (`standalone_console.lua`, `pty_osc52_spec.py`, `tests/run.sh`). Follow with T039 (`tests/ui_spec.lua`) after T032 and T036.
  - Implementation runs in order from T040 (`ui/theme.lua`) to T041 (`ui/init.lua`) to T042 (`plugins/ui.lua`).
- **Phase 7 (`US5`)**:
  - Tests first: `T043` (`tests/core_spec.lua`).
  - Impl Batch (`T044`, `T045`) — 2 distinct files (`core/autocmds.lua` vs `plugins/ui.lua`) after `T043`.

---

## Parallel Examples

### Parallel Example: Phase 2 Foundational (Batch 1)

```text
- T003 lua/azalea/plugin_manifest.lua
- T004 lazy-lock.json (all nine D1 pins)
- T005 lua/azalea/config.lua
- T006 lua/azalea/core/root.lua
- T007 lua/azalea/core/options.lua
```

### Parallel Example: User Story 2 Implementation Batch (`lua/azalea/core/`)

```text
- T025 lua/azalea/core/ssh.lua
- T026 lua/azalea/core/largefile.lua
- T027 lua/azalea/core/keymaps.lua
- T028 lua/azalea/core/autocmds.lua
- T029 lua/azalea/core/sessions.lua
- T030 lua/azalea/core/terminal.lua
```

### Parallel Example: User Story 4 Tests Batch 1

```text
- T036 tests/fixtures/standalone_console.lua
- T037 tests/pty_osc52_spec.py (after T024)
- T038 tests/run.sh (after T002 and T004)
```

---

## Implementation Strategy

### MVP First (Slice 1 + Slice 2 = User Story 1)

1. Complete **Phase 1 (Setup)** and **Phase 2 (Foundational)** for the Slice 1 CI gate. Record the Devon release pin in T004, then verify `stylua --check .`, CI `loadfile`, and `tests/run.sh --unit` on `0.12.0` and `0.12.6` before adding `init.lua`.
2. Complete **Phase 3 (User Story 1 — P1 🎯 MVP)** → **Slice 2 CI-green gate** (author `tests/install_spec.sh`, land CI prereqs + startup-only IP observer, UI bootstrap, complete mode-accurate `install.sh`, then `init.lua` last so every commit stays CI-green; verify `T022` passing across `0.12.0` & `0.12.6`).
3. **STOP and VALIDATE**: Confirm reversible copy/symlink install/restore, unprovisioned single diagnostic, and zero-IP offline startup independently before proceeding.

### Incremental Delivery (Slice 3 = US2 → US3 → US4 → US5; Slice 4 = Polish)

1. Add **Phase 4 (`US2`, P1)** → native remote editing core, large-file/plain-read, guarded Undotree, single terminal, passive `:checkhealth azalea`, `--core` & PTY OSC 52.
2. Add **Phase 5 (`US3`, P2)** → `oil.nvim`, root-anchored `fzf-lua`/`grug-far` (selective replace), clean-install `<leader>fs`, `<leader>j` flash, `<leader>bd`, `gs*`, manual `<leader>?`.
3. Add **Phase 6 (`US4`, P2)** for the Devon host bridge, health check 7 `OK` assertions, the same console fixture with Devon alone and inside Azalea, and PTY resize.
4. Add **Phase 7 (`US5`, P3)** → **Slice 3 Gate** (RGB + low-color colorscheme gating, `icon_style`, full personalization & scope-boundary tests, completing Slice 3).
5. Finish **Phase 8 (Polish)** → **Slice 4 Gate** (full `tests/run.sh` orchestrator, CI suite wiring, bilingual docs parity, `specify integration status`, full [quickstart.md](quickstart.md) tiered report).

---

## Notes

- `[P]` tasks touch distinct files with zero dependency on unfinished tasks in their batch (see explicit wave boundaries in `Parallel Opportunities`).
- Implementing tasks cite each constrained field by `Entity.field` at its model definition. Devon owns its shared view types and progress snapshots. [Data model](data-model.md)
- Scope buffer-local `nvim_create_autocmd` calls with `buffer` alone on both Neovim `0.12.0` and `0.12.6`. Leave global `vim.o.winborder` unset at `""`. Keep `vim.env.PATH` and the shipped `lazy-lock.json` immutable.
- Keep `local.lua`, backups, runtime logs (`.nvimlog`, `nvim.log`), and machine-specific paths out of Git per [AGENTS.md](../../AGENTS.md).

## Phase 9: Convergence

- [X] T051 CRITICAL Bind the staged plugin working trees to the nine pinned checkouts through both editor probes and backup creation in `install.sh`. Reject same-HEAD content drift and test it in `tests/install_faults.sh` per Constitution II, FR-006, US1/AC5 and T018–T019 (contradicts)
- [X] T052 CRITICAL Preserve explicit executable path semantics in `lua/azalea/core/toolchains.lua`. Test missing intermediate directories and symlink parents before `..` for host and project bindings in `tests/core_spec.lua` per Constitution I and its toolchain constraint, FR-015 and T008 (contradicts)
- [X] T053 Restore compatible additions inside read-only config directories and remove verified swap payloads safely in `install.sh`, preserving exact modes, retry validation and unrelated data. Exercise read-only trees in the installer suite per FR-005, SC-001 and T020 (partial)
- [X] T054 [P] Resolve the nearest repository from local Oil directories and unnamed buffers in `lua/azalea/core/root.lua`. Exercise nested directories with project tools and fallback cwd in navigation tests per US3/AC2, T006 and T034 (partial)
- [X] T055 [P] Preserve plain-read and large-file window settings on focus changes between visible documents in `lua/azalea/core/largefile.lua`. Test split isolation and ordinary reopening per US2/AC3, FR-009 and T026 (partial)
- [X] T056 [P] Isolate inherited XDG search directories for the staged Neovim probes in `install.sh` and the offline, smoke and PTY test runners. Verify that host plugin paths cannot enter the clean runs per plan Testing, FR-014, T038 and T046 (partial)
- [X] T057 Exercise actual Flash jumps and manual WhichKey display, including unchanged native keys after activation, in the provisioned navigation tests per US3/AC3, US3/AC5 and T033 (partial)
- [X] T058 [P] Verify real selection, Escape and focus from a live Devon detail pane and render the standalone client's active progress through the host statusline in `tests/ui_spec.lua` and `tests/fixtures/standalone_console.lua` per US4/AC5, US4/AC9 and T039 (partial)
- [X] T059 [P] Apply appearance once per confirmed terminal capability in `lua/azalea/core/autocmds.lua`. Assert the requested initial mode independently and count repeated versus real transitions in profile tests per US5/AC1–2 and T043–T044 (partial)

## Phase 10: Convergence

- [X] T060 CRITICAL Recheck the entire staged configuration and all nine plugin inventories in `install.sh` before marking the backup ready and publishing any destination. Inject changes to an already recorded replacement while recording the last plugin in `tests/install_faults.sh` and assert zero live writes per FR-006, US1/AC5, SC-002 and T019/T051 (contradicts)
