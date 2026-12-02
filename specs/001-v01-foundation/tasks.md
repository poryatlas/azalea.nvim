# Tasks: Azalea v0.1 Foundation

**Input**: Design documents from `specs/001-v01-foundation/`

**Prerequisites**: [plan.md](plan.md) (required), [spec.md](spec.md) (required), [research.md](research.md), [data-model.md](data-model.md), [quickstart.md](quickstart.md), [contracts/](contracts/installer-cli.md)

**Tests**: Explicitly required by [spec.md](spec.md) (`SC-001`–`SC-007`), [constitution.md](../../.specify/memory/constitution.md) (Principle VI), [plan.md](plan.md), and [quickstart.md](quickstart.md) across Neovim `0.12.0` and `0.12.6`. Within each user story phase, contract and integration tests are authored FIRST (expected to fail before implementation), followed by implementation tasks and a passing verification checkpoint.

**Organization** — 50 tasks across eight phases. User stories `US1`–`US5` appear in priority order with independent verification checkpoints. Top-level `init.lua` lands in Phase 3 after the CI prerequisites, Base UI bootstrap, and `install.sh`. [Four-slice delivery order](plan.md#delivery-slices--ci-sequencing)

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel with same-batch tasks (distinct files, zero dependency on incomplete tasks in that batch; see `Parallel Opportunities` for wave boundaries)
- **[Story]**: User story label (`[US1]`–`[US5]`) for user story phases only; omitted in Setup, Foundational, and Polish phases
- All repository paths are relative to the repository root (`azalea.nvim/`)

---

## Phase 1: Setup (Shared Infrastructure — Slice 1 Start)

**Purpose**: Establish formatting rules and the multi-mode offline test runner skeleton (`--unit`, `--core`, `--ui`, `--standalone`, `--install`) so every phase has an explicit, isolated invocation target.

- [ ] T001 [P] Create StyLua formatting configuration (2-space indentation, Unix LF, `column_width = 120`) in `stylua.toml` per [plan.md](plan.md#source-code-repository-root)
- [ ] T002 [P] Create offline test runner skeleton in `tests/run.sh` supporting `NVIM_BIN` / `GIT_BIN` selection and explicit mode dispatch (`--unit` launching unprovisioned `AZALEA_TEST_SUITE=unit` in `tests/core_spec.lua` under `-u NONE -i NONE --noplugin` with the repository root prepended to `runtimepath`; `--core` launching provisioned `AZALEA_TEST_SUITE=core` in `tests/core_spec.lua`) per [plan.md](plan.md#delivery-slices--ci-sequencing)

---

## Phase 2: Foundational (Blocking Prerequisites — Slice 1 Core Foundation)

**Purpose**: Build single-source plugin metadata, immutable lock pins, configuration loading, root/toolchain resolution, standalone `lazy.nvim` bootstrap, baseline plugin specs, and unprovisioned `--unit` tests. Top-level `init.lua` stays deferred until Phase 3 so CI runs StyLua and `loadfile` across `0.12.0` and `0.12.6` without booting an unprovisioned data directory.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

**External prerequisite** — Publish `poryatlas/devon.nvim` `v0.1.0` and record its peeled 40-character commit SHA in research D1 and `lazy-lock.json`. The release gates T004 and completion of Phase 2 before Slice 2 lock-commit provisioning. [Research D1](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson)

- [ ] T003 [P] Create the pure-data manifest in `lua/azalea/plugin_manifest.lua` with `PluginManifestEntry.name`, `PluginManifestEntry.repo`, `PluginManifestEntry.tier`, `PluginManifestEntry.release`, `PluginManifestEntry.branch`, and `PluginManifestEntry.feature_flag`. Include `devon.nvim` (`poryatlas/devon.nvim`, `main`, `core`, `v0.1`). [Data model](data-model.md#11-pluginmanifestentry-luaazaleaplugin_manifestlua) · [Research D2](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins)
- [ ] T004 [P] Create `lazy-lock.json` with all nine required `LockfileEntry.branch` and `LockfileEntry.commit` values. Preserve the eight verified pins and use the actual peeled commit SHA of published `devon.nvim` `v0.1.0` after recording it in D1. [Data model](data-model.md#12-lockfileentry-lazy-lockjson) · [Research D1](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson)
- [ ] T005 [P] Implement local configuration defaults, runtimepath existence check, and container/atomic validation units in `lua/azalea/config.lua` implementing `LocalOverrideConfig.colorscheme`, `LocalOverrideConfig.icon_style`, `LocalOverrideConfig.autoformat`, `LocalOverrideConfig.largefile`, `LocalOverrideConfig.features`, `LocalOverrideConfig.tools`, `LocalOverrideConfig.toolchains`, and `LocalOverrideConfig.projects` per [data-model.md](data-model.md#3-local-override-profile-localoverrideconfig--executable-resolution) and [contracts/local-config-schema.md](contracts/local-config-schema.md#1-loading--validation-semantics-requireazaleaconfig)
- [ ] T006 [P] Implement inspectable project root resolver (`:AzaleaRoot`: nearest `.git` directory or linked-worktree file -> deepest attached LSP workspace -> window-local `getcwd()`) in `lua/azalea/core/root.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore)
- [ ] T007 [P] Implement native Neovim `0.12.0`–`0.12.6` baseline editor options (`mouse = ""`, `clipboard = ""`, `ui2` disabled, native `diffopt`) in `lua/azalea/core/options.lua`. Leave `vim.o.winborder` unset at its default `""`. [Research D5](research.md#d5-neovim-0120-vs-0126-api-compatibility-resize-plain-read--colorscheme-rules)
- [ ] T008 Implement REQ-TOOL-01 executable resolver (`projects` -> `toolchains` -> verified managed tier [`not_provisioned_in_v0.1`] -> read-only host `PATH`, halting on broken explicit bindings without mutating `vim.env.PATH`) in `lua/azalea/core/toolchains.lua` implementing `ExecutableResolutionResult.name`, `ExecutableResolutionResult.status`, `ExecutableResolutionResult.source`, `ExecutableResolutionResult.path`, `ExecutableResolutionResult.managed_tier`, and `ExecutableResolutionResult.error` per [data-model.md](data-model.md#31-executableresolutionresult-luaazaleacoretoolchainslua) and [contracts/local-config-schema.md](contracts/local-config-schema.md#4-executable-resolution-precedence-luaazaleacoretoolchainslua) (depends on T005, T006)
- [ ] T009 Implement deterministic core module loader (loading `options`, `root`, `toolchains`, and safely loading additional core submodules added in Phase 4) in `lua/azalea/core/init.lua` (depends on T006, T007, T008)
- [ ] T010 [P] Register baseline UI plugin specs for `catppuccin`, `mini.nvim` (5 Core modules), `devon.nvim`, and `which-key.nvim` from `plugin_manifest.lua` in `lua/azalea/plugins/ui.lua`. Devon's pin comes from T004 after the `v0.1.0` release. Reserve `devon.setup()` for the host bridge. (Batch 2, depends on T003, T005) [Research D2](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins)
- [ ] T011 [P] Create baseline navigation-tier plugin spec registrations (`fzf-lua`, `oil.nvim`, `grug-far.nvim`, `flash.nvim`) referencing `plugin_manifest.lua` in `lua/azalea/plugins/navigation.lua` per [research.md](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins) (Batch 2; depends on T003, T005, T008)
- [ ] T012 Implement standalone `lazy.nvim` bootstrap outside `lua/azalea/plugins/` in `lua/azalea/lazy.lua`: check presence of all 9 required v0.1 checkouts under `stdpath("data") .. "/lazy/"`; when any checkout is missing, set `vim.g.azalea_provisioned = false`, emit one actionable error naming missing path(s) and `sh install.sh --install`, perform zero network I/O, and return `false` so callers skip plugin-dependent setup cleanly; when all 9 exist, set `vim.g.azalea_provisioned = true`, invoke `lazy.setup` with `install.missing = false`, `checker.enabled = false`, and explicit imports of `azalea.plugins.ui` and `azalea.plugins.navigation`, and return `true` per [research.md](research.md#d2-single-source-plugin-manifest--bootstrap-outside-luaazaleaplugins) (depends on T003, T010, T011)
- [ ] T013 Author unprovisioned `AZALEA_TEST_SUITE=unit` tests in `tests/core_spec.lua` covering `plugin_manifest.lua` + `lazy-lock.json` alignment, `config.lua` container/atomic/runtime-error validation units, `root.lua` worktree resolution, `toolchains.lua` precedence & broken-override halt, and `lazy.lua` missing-checkout single error & `vim.g.azalea_provisioned == false` return (including missing on-demand checkout), and verify `sh tests/run.sh --unit` passes on both Neovim `0.12.0` and `0.12.6` (depends on T002, T004, T009, T012)

**Checkpoint (Slice 1 Gate)**: Foundational modules and unprovisioned unit tests pass `stylua --check .`, CI `loadfile` syntax validation, and `NVIM_BIN=... sh tests/run.sh --unit` on both `0.12.0` and `0.12.6` with `init.lua` still deferred.

---

## Phase 3: User Story 1 - Safe, Reversible Installation and Offline-Ready Launch (Priority: P1) 🎯 MVP

**Goal**: Deliver the reversible POSIX installer (`install.sh`), top-level `init.lua`, Base UI bootstrap shell, CI prerequisite provisioning + startup-only IP observer, and self-contained offline installer contract suite (`tests/install_spec.sh`) so users can safely run `--check`, mode-accurate copy/symlink `--install`, `--restore <id>`, and zero-network post-`VimEnter` launches on Neovim `0.12.0` and `0.12.6`.

**Independent Test**: Run `sh tests/install_spec.sh` (using its self-contained `--plugin-cache` real-pin & synthetic mirror builder under `unshare -rn`) and `sh install.sh --check` / `--install` / `--install --symlink` / `--restore <id>` on disposable XDG roots, verifying: write-free `--check`, distinct installed-copy vs `--source` `local.lua` profiles in BOTH copy and symlink modes (including booting the published symlink), all `SC-002` failure injections, hierarchical locks & `SIGKILL` staging vs live-`mv` behavior, multi-destination & last-destination restore conflict preflight, all `install` and `restore` swap recovery boundaries, unprovisioned `init.lua` launch through `VimEnter` producing exactly one actionable diagnostic, and hardened `--cmd` + `-c` + `timeout` + `strace -f -s 0` zero-IP offline startup on both `0.12.0` and `0.12.6`.

### Tests for User Story 1 (Author First — Expected to Fail Before Implementation)

- [ ] T014 [US1] Author self-contained offline POSIX installer & startup contract suite (including local `--plugin-cache` real-pin/synthetic mirror builder and `GIT_BIN` selection for Git `2.17` & `2.50`) in `tests/install_spec.sh` covering: write-free `--check` & `--check --symlink` (live XDG remains absent; with valid installed `rg` and broken `--source` `rg`, `--check` exits `0` and `--check --symlink` exits `2`); copy-mode and symlink-mode install/restore with distinct installed vs `--source` `local.lua` profiles (including valid installed `rg` vs broken `--source` `rg` failing `--symlink` in Phase B while passing copy `--install`, malformed/non-Catppuccin profiles, and booting the published symlink); mixed `absent`/`dir`/`file`/relative & dangling `symlink` (incl. tab/newline paths); all `SC-002` failures asserting exact exit code, live tree untouched, and backup state (incompatible/missing editor `< 0.12.0` -> exit `2`, failed fetch -> exit `3`, wrong SHA vs `lazy-lock.json` -> exit `3`, unloadable on-demand foundation component -> exit `3`, unselected v0.2/v0.3 entries allowed absent); hierarchical `flock` contention (exact-leaf, `config == lazy/<name>`, nested `config/nvim` vs `config/nvim/nvim`, sibling non-contention, cross-`XDG_STATE_HOME`/`TMPDIR`, `SIGKILL` during staging vs live `mv`); restore `TMPDIR`-in-original-dest rejection; last-destination `.gitignore`-ignored file & user `.git` state conflict proving preflight precedes the first mutation; interrupted multi-destination install between destination A (`swap.tsv` `phase=done`) and unjournaled destination B (no `op=install` row in `swap.tsv`, tested across BOTH `status == ready` AND interrupted `status == restoring`: succeeds skipping B when B matches `manifest.tsv`, and rejects with exit `4` before mutating any destination when someone created a published-only symlink at B); multi-destination interrupted restore & per-entry merge recovery with BOTH preserved `lua/azalea/local.lua` (shared across archive and published inventories) AND post-install `notes.txt` across all three points (between renames, after the second rename, and on completed-leaf `status == restoring` retry while remaining leaves match `published.tsv`, asserting both files survive intact, leftover published-only files are rejected, AND a stale/missing `notes.txt` in `W/restore` or `D` while `W/old` holds a newer `notes.txt` aborts with exit `4` preserving `W/old` before cleanup); `prior_kind=absent` removal & `prior_kind=symlink` recreation; retry after ALL 3 `install` `swapping` states (pre-first-rename, between-renames, post-second-rename) and ALL `restore` states (`staging`, pre-rename, between-renames, post-second-rename, `cleanup`); markerless & recycled-inode dir preservation; cross-filesystem swap; and booting real `init.lua` through `VimEnter` with one on-demand checkout missing asserting exactly one actionable diagnostic and zero secondary errors per [quickstart.md](quickstart.md#3-installer-readiness-staged-copysymlink--restore-validation) and [spec.md](spec.md#success-criteria-mandatory)

### Implementation for User Story 1 (Slice 2 Entry, CI Startup Gate & Reversible Installer)

- [ ] T015 [P] [US1] Update `.github/workflows/ci.yml` to verify/provision `fzf`, `rg` (`ripgrep`), `fd` (`fd-find` with an executable `fd` shim when packaged as `fdfind`), and `flock` AND upgrade CI's post-`VimEnter` startup-only smoke check on Neovim `0.12.0` and `0.12.6` to use the hardened `--cmd` IP-operation observer (`_G.__azalea_smoke_pre_ran == true`) + `-c` drained `VimEnter` assertions verifying `vim.g.azalea_provisioned == true` (rejecting empty/unloaded XDG launches) + `timeout` exit-status check + `strace -f -s 0` sockaddr check (with explicit `VERIFIED`/`UNAVAILABLE` reporting) before `sh install.sh --install --symlink` executes per [plan.md](plan.md#delivery-slices--ci-sequencing) and [quickstart.md](quickstart.md#4-network-isolated-post-vimenter-startup-oil--health-smoke-both-endpoints) (Impl Batch 1)
- [ ] T016 [P] [US1] Create the idempotent `ui.setup(opts?)` bootstrap in `lua/azalea/ui/init.lua` for provisioned launches. T041 completes the Devon host bridge in Phase 6. (Impl Batch 1) [Delivery order](plan.md#delivery-slices--ci-sequencing)
- [ ] T017 [P] [US1] Implement `install.sh` CLI argument parsing (`--check`, `--install`, `--symlink`, `--restore <id>`, `--nvim`, `--git`, `--source`, `--backup-root`, `--plugin-cache`), exit codes `0`–`5`, pure-POSIX format-v1 percent-encoding helpers, `TMPDIR`/exclusive-workdir placement & ancestor-resolved/leaf-preserved overlap preflight, write-free Phase A probes (`NVIM_LOG_FILE=/dev/null`, disjoint temp `XDG_*`, Neovim `>= 0.12.0`/glibc remediation, Git `>= 2.17`, `flock`, disk/inodes, manifest/lock validation), and hierarchical `/tmp/azalea-locks-uid-<uid>/` `flock -s/-x` locking (closing lock FDs in probe/staging children while retaining them across live-mutation children) in `install.sh` per [contracts/installer-cli.md](contracts/installer-cli.md) and [data-model.md](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine) (Impl Batch 1; depends on T003, T004)
- [ ] T018 [US1] Implement `install.sh` post-lock live overlap recheck, mode-specific profile handling (copy mode: existing Azalea copy recognition & locked installed `local.lua` snapshot excluding `--source/lua/azalea/local.lua`; symlink mode: `--source/lua/azalea/local.lua` or defaults, never mutating `--source` or `lazy-lock.json`), Phase B `toolchains.resolve` validation against that exact mode profile (and read-only in `--check` respecting `--symlink`), Git < 2.19 `clone --no-checkout` + `checkout --detach` staging with `--plugin-cache` & `--git`/`GIT_BIN` support, and two-pass staging verification (Pass 1 clean defaults exercising all 9 foundation components including on-demand plugins + Pass 2 booting the exact copy replacement or staged symlink target) in `install.sh` per [contracts/installer-cli.md](contracts/installer-cli.md#1-command-interface) and [research.md](research.md#d3-reversible-posix-installer-preflight-ordering-kernel-released-locks--recoverable-swaps) (depends on T008, T017)
- [ ] T019 [US1] Implement `install.sh` checksummed backup creation (`status`, `manifest.tsv`, `parents.tsv`, `published.tsv`, `swap.tsv`, `checksums.sha256`) and confirmed-acquisition same-filesystem `PublishSwap` with ordered `phase=cleanup` teardown in `install.sh` implementing `BackupDestinationRecord.order`, `BackupDestinationRecord.role`, `BackupDestinationRecord.target_path`, `BackupDestinationRecord.prior_kind`, `BackupDestinationRecord.prior_link_target`, `BackupDestinationRecord.archive_relpath`, `BackupDestinationRecord.archive_sha256`, `CreatedParentRecord.order`, `CreatedParentRecord.dir_path`, `PublishedEntryRecord.role`, `PublishedEntryRecord.dest_path`, `PublishedEntryRecord.published_kind`, `PublishedEntryRecord.rel_path`, `PublishedEntryRecord.entry_kind`, and `PublishedEntryRecord.expected_digest_or_target` per [data-model.md](data-model.md#2-installation-backup-published-inventory--contention-lock-installation-backup-record) (depends on T018)
- [ ] T020 [US1] Implement `install.sh` `--restore <id>` pipeline: pure-POSIX zero-temp-file `ParseBackupPathsReadOnly` before `TMPDIR`/workdir placement & Phase A probes, hierarchical locking over backup + recorded leaves + plugin parent, post-lock backup revalidation (`status` in `{ready, restoring}` & `checksums.sha256`), full-tree + `.git` preflight across all destinations (across BOTH `status == ready` AND `status == restoring`, making `manifest.tsv` decisive for any unjournaled leaf with no `op == "install"` row in `swap.tsv` — skipping exact prior matches and rejecting every mismatch including a published-only symlink before mutating any destination; for `prior_kind == "dir"`, using one unified per-entry merge validator across between-renames `W/restore`, post-second-rename `D`, and completed-leaf `status == restoring` retry that verifies every archived entry including shared paths such as `lua/azalea/local.lua`, preserves compatible additions such as `notes.txt`, rejects leftover published-only entries, AND verifies every compatible addition in `W/old` matches the replacement in kind and SHA-256 / raw `readlink` target before entering `phase=cleanup`, aborting with exit `4` preserving `W/old` on any missing/stale mismatch), `prior_kind`-aware `ReverseRestoreSwap` (`absent` removal-only, `dir`/`file` archive + compatible additions, `symlink` decoded `prior_link_target` + raw `readlink` verification), complete `install`/`restore` phase- and `op`-aware retry across every rename boundary (never deleting markerless dirs), ordered teardown, and `parents.tsv` empty-only `rmdir` pruning in `install.sh` per [contracts/installer-cli.md](contracts/installer-cli.md#3-non-negotiable-invariants) and [research.md](research.md#d3-reversible-posix-installer-preflight-ordering-kernel-released-locks--recoverable-swaps) (depends on T019)
- [ ] T021 [US1] Create minimal top-level editor entrypoint in `init.lua` enforcing the Neovim `>= 0.12.0` version floor, leader keys, `config.load()`, `core.setup()`, and `local provisioned = require("azalea.lazy").setup()`, calling `require("azalea.ui").setup()` ONLY when `provisioned == true` so an unprovisioned launch emits exactly one actionable diagnostic while keeping the native editor usable (landed after T015, T016, and T020 so every individual commit stays CI-green) per [plan.md](plan.md#source-code-repository-root) (depends on T009, T012, T015, T016, T020)
- [ ] T022 [US1] Execute `tests/install_spec.sh` (using real-pin & synthetic `--plugin-cache` mirrors) and hardened startup-only smoke on both Neovim `0.12.0` and `0.12.6` (plus Git `2.17` & `2.50` when available), confirming every US1 contract test transitions to passing and producing Slice 2 two-version 9-pin qualification evidence (depends on T014, T021)

**Checkpoint (Slice 2 / MVP Gate)**: `sh install.sh --check`, copy & symlink `--install`, `--restore <id>`, `sh tests/install_spec.sh`, unprovisioned `init.lua` single-diagnostic launch, and hardened `unshare -rn` post-`VimEnter` startup smoke all pass independently on `0.12.0` and `0.12.6` (Oil and health smoke remain gated at their owning phases).

---

## Phase 4: User Story 2 - Keyboard-Only Remote Editing, Large-File Reading, and Passive Health Diagnostics (Priority: P1)

**Goal**: Deliver the full native-first editor core (copy-only OSC 52 SSH clipboard, tunable large-file tier + `:AzaleaPlainRead` restoration, guarded `nvim.undotree`, explicit sessions, single reusable terminal across tabs) and escalation-timed passive `:checkhealth azalea`, verified via `--core` headless and dual-endpoint PTY tests.

**Independent Test**: Run `NVIM_BIN=... sh tests/run.sh --core` and `NVIM_BIN=... python3 tests/pty_osc52_spec.py` on both Neovim `0.12.0` and `0.12.6` verifying internal vs explicit OSC 52 copy bytes (`v`/`V`/`b`) with cached paste and zero default read queries, inclusive `1 MiB` / `25,000`-line automatic tier plus `:AzaleaPlainRead` + ordinary `:edit` buffer/window restoration and second-window isolation, guarded `<leader>uu` opening `:Undotree` only on modifiable non-readonly normal buffers, single reusable `<leader>tt` buffer across two tabpages, explicit `<leader>ss`/`<leader>sl` sessions, and passive `:checkhealth azalea` checks 1–6 completing within `<= 5,000 ms` (including `SIGTERM`-ignoring probe escalation within `<= 2,000 ms`) with zero daemons started.

### Tests for User Story 2 (Author First — Expected to Fail Before Implementation)

- [ ] T023 [P] [US2] Add provisioned `AZALEA_TEST_SUITE=core` US2 contract tests to `tests/core_spec.lua` (kept isolated from `AZALEA_TEST_SUITE=unit`) covering copy-only OSC 52 cache semantics (`v`/`V`/`b`, trailing empty lines, zero default queries, opt-in `osc52_bidirectional`), inclusive `1 MiB` / `25,000`-line largefile thresholds (+ `threshold - 1` negative controls), `:AzaleaPlainRead` + ordinary `:edit` buffer/window restoration & second-window isolation, guarded `<leader>uu` opening `:Undotree` vs blocking read-only buffers, single reusable `<leader>tt` `bufnr` across two tabs, explicit `<leader>ss`/`<leader>sl` sessions, and `:checkhealth azalea` passive states & `SIGTERM`-ignoring slow-probe escalation/reap within `<= 2,000 ms` / `<= 5,000 ms` (Tests Batch; depends on T013)
- [ ] T024 [P] [US2] Author direct PTY and `tmux` OSC 52 test suite in `tests/pty_osc52_spec.py` verifying outgoing copy sequences for `v`/`V`/`b` selections, session-cached `"+p`, zero clipboard read queries under default settings, and keyboard-only (`mouse = ""`) operation on both Neovim `0.12.0` and `0.12.6` per [quickstart.md](quickstart.md#5-automated-contract-suite-standalone-client-isolation--dual-endpoint-pty--osc-52) (Tests Batch)

### Implementation for User Story 2

- [ ] T025 [P] [US2] Implement copy-only OSC 52 provider (installed before first clipboard probe) with deep-copied per-register (`+`/`*`) `{ lines, regtype }` session cache preserving trailing empty lines and `v`/`V`/`b` selection types, plus opt-in `features.osc52_bidirectional` paste queries in `lua/azalea/core/ssh.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#1-ssh--clipboard-contract-luaazaleacoresshlua) (Impl Batch)
- [ ] T026 [P] [US2] Implement tunable inclusive large-file tier (`BufReadPre` `>= largefile.max_bytes`, `BufReadPost` `>= largefile.max_lines`, retaining editability, filetype, highlighting, and folds while deferring auxiliary decorations) and `:AzaleaPlainRead [file]` (read-only unfolded no-syntax/highlight with per-window option snapshots, ordinary `:edit` restoration of `modifiable`/`readonly`/`syntax`/`foldenable`, and second-window isolation, using `buffer` for buffer-local autocmds) in `lua/azalea/core/largefile.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#2-large-file-tier--plain-text-reading-luaazaleacorelargefilelua) (Impl Batch)
- [ ] T027 [P] [US2] Implement core keymaps and guarded `<leader>uu` (checking `buftype == ""`, `modifiable == true`, `readonly == false` before executing `:packadd nvim.undotree` followed by `:Undotree`, refusing read-only/special buffers without mutating `modified` or undo state) in `lua/azalea/core/keymaps.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch)
- [ ] T028 [P] [US2] Implement core autocmds (yank highlight, split equalization on terminal resize, and RGB colorscheme gating hook surface using `buffer`-only on buffer-local autocmds without combining `buffer` and `pattern`) in `lua/azalea/core/autocmds.lua` per [research.md](research.md#d5-neovim-0120-vs-0126-api-compatibility-resize-plain-read--colorscheme-rules) (Impl Batch)
- [ ] T029 [P] [US2] Implement explicit project session save/load (`<leader>ss`, `<leader>sl`) via `:mksession!` stored under `vim.fn.stdpath("state") .. "/azalea/sessions/<root-hash>.vim"` with zero auto-restore on startup in `lua/azalea/core/sessions.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch; depends on T006)
- [ ] T030 [P] [US2] Implement single reusable named bottom split `:terminal` buffer toggled by `<leader>tt` across all tabpages (hiding in current tab while keeping shell alive, re-attaching the exact same `bufnr` across tabs, recreating cleanly after exit/wipe) in `lua/azalea/core/terminal.lua` per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch)
- [ ] T031 [US2] Wire `ssh`, `largefile`, `keymaps`, `autocmds`, `sessions`, and `terminal` deterministically (installing `ssh` before any clipboard probe) in `lua/azalea/core/init.lua` (depends on T009, T025, T026, T027, T028, T029, T030)
- [ ] T032 [US2] Implement passive `:checkhealth azalea` diagnostics in `lua/azalea/health.lua`. Use one `5,000 ms` monotonic deadline (`4,600 ms` probe cutoff and `400 ms` to reap), concurrent `vim.system` probes with independent `vim.uv.new_timer()` escalation (`SIGTERM` at `min(1,800 ms, remaining)`, `SIGKILL` 150 ms later), and passive classification of the nine pins. Report shared `toolchains.resolve()` results (`managed_tier = "not_provisioned_in_v0.1"` and broken-override `ERROR`), `TMPDIR` writability, disk and inodes, and zero daemons started. Check 7 uses `Base UI: devon.nvim` (with `api_level` and capability checks), `Base UI: mini.input`, `Base UI: fzf-lua vim.ui.select`, `Base UI: devon table`, and `Base UI: devon status` (with `%` escaping). (depends on T004, T005, T008, T031) [Health contract](contracts/health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea)

**Checkpoint**: `NVIM_BIN=... sh tests/run.sh --core` (US2 suite, including health checks 1–6, 0 daemons, and `SIGTERM`-ignoring deadline; check 7 Base UI readiness verified at Phase 6) and `NVIM_BIN=... python3 tests/pty_osc52_spec.py` pass on both `0.12.0` and `0.12.6`.

---

## Phase 5: User Story 3 - Fast Project Navigation, Directory Editing, Multi-File Replace, and Screen Jumping (Priority: P2)

**Goal**: Deliver full keyboard-first navigation, first-launch directory editing, root-anchored fuzzy search (including clean-install `<leader>fs` symbol fallback), selective multi-file replace, dedicated `<leader>j` screen jumping, layout-preserving buffer deletion, delimiter surround editing, and manual-only key help.

**Independent Test**: Run `NVIM_BIN=... sh tests/run.sh --core` and Oil first-launch `nvim .` smoke on both `0.12.0` and `0.12.6`, verifying `oil` filetype on first launch, root-anchored `<leader>ff`/`<leader>fg`/`<leader>fb`/`<leader>fs` using `toolchains.resolve()` binaries (exercising `<leader>fs` on both a clean Lua buffer lacking `locals` queries and a plain-text buffer), selective `GrugFar` replacement updating a confirmed match while leaving an unconfirmed match intact, `<leader>j` preserving `s`/`S`/`/`/`f`/`F`/`t`/`T`/`;`/`,`, `<leader>bd` preserving splits and prompting on modified buffers, `gs*` surround mappings, and manual-only `which-key` (`triggers = {}`).

### Tests for User Story 3 (Author First — Expected to Fail Before Implementation)

- [ ] T033 [US3] Add provisioned US3 navigation contract tests to `tests/core_spec.lua` (`AZALEA_TEST_SUITE=core`) covering first-launch `nvim .` (`oil`), root-anchored `fzf-lua` & `grug-far` tool bindings, selective multi-file `GrugFar` replacement confirming one match is replaced while an unconfirmed match remains untouched, clean-Lua and plain-text `<leader>fs` fallback when `locals` query is `nil`, `<leader>j` single-owner jump preserving standard motion/search keys, `<leader>bd` split preservation, `gs` surround mappings, and manual-only `which-key` (`triggers = {}`) on both `0.12.0` and `0.12.6` (depends on T023)

### Implementation for User Story 3

- [ ] T034 [P] [US3] Complete navigation plugin specs in `lua/azalea/plugins/navigation.lua`: `oil.nvim` (`lazy = false`, default directory explorer for `nvim .`, `-` parent mapping), `fzf-lua` (`<leader>ff`, `<leader>fg`, `<leader>fb`, `<leader>fs` checking LSP `documentSymbol` -> valid parser AND non-nil `vim.treesitter.query.get(lang, "locals")` -> deterministic `fzf-lua.blines` fallback, anchored to `root.resolve()` and using `toolchains.resolve()` binaries for `fzf`/`rg`/`fd`), `grug-far.nvim` (`<leader>sr` / `:GrugFar`, anchored to `root.resolve()` with `toolchains.resolve("rg")`), and `flash.nvim` (Normal `<leader>j` only, `modes.char.enabled = false`, `modes.search.enabled = false`) per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch; depends on T011, T033)
- [ ] T035 [P] [US3] Complete editing-aid and key-help configurations in `lua/azalea/plugins/ui.lua`: `mini.surround` (`gs` prefix: `gsa`/`gsd`/`gsr`/`gsf`/`gsF`/`gsh`/`gsn`), `mini.bufremove` (`<leader>bd` preserving window splits and prompting on modified buffers), and `which-key.nvim` (`triggers = {}`, manual `<leader>?` only) per [contracts/health-and-core.md](contracts/health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) (Impl Batch; depends on T010, T033)

**Checkpoint**: `NVIM_BIN=... sh tests/run.sh --core` (US2 + US3) and Oil first-launch `nvim .` smoke pass on both `0.12.0` and `0.12.6`.

---

## Phase 6: User Story 4 - Shared Base UI for Interactive External-Tool Consoles (Priority: P2)

**Goal** — Complete the two-file Devon host bridge under `lua/azalea/ui/`, integrate global prompts and single-line statusline progress, and verify portable console behavior and Base UI health on Neovim `0.12.0` and `0.12.6`.

**Independent Test** — On both editor versions, run `NVIM_BIN=... sh tests/run.sh --ui`, `NVIM_BIN=... sh tests/run.sh --standalone`, and `NVIM_BIN=... python3 tests/pty_osc52_spec.py`. Verify Devon's native console behavior with and without the Azalea host, the five `OK Base UI:` readiness lines, and terminal reflow with focus in the detail pane or filter prompt.

### Tests & Portable Fixture for User Story 4 (Author First — Expected to Fail Before Implementation)

- [ ] T036 [P] [US4] Create `tests/fixtures/standalone_console.lua`. Call `require("devon")` directly, check `devon.api_level` and `devon.has(...)`, and use Devon's responsive layout, stable-ID tree, multilingual table, bounded log, live filter, and confirmation. Use `DevonRowSpec` and `DevonTreeNode` with stable backend IDs and namespaced progress keys. The same fixture runs with Devon's defaults or shares Azalea's theme and progress, with zero Azalea module probes or Devon setup calls by the fixture. (Tests Batch 1) [Devon models](data-model.md#41-devon-models) · [Standalone client contract](contracts/base-ui-api.md#3-portable-standalone-client-contract-clientsnvim)
- [ ] T037 [P] [US4] Extend `tests/pty_osc52_spec.py` to exercise Devon layout reflow from wide to narrow and back with focus in the detail pane and the filter prompt. Verify that `pane_rebind` follows rebuilt pane windows, prompt input survives, and reflow leaves no stray borders or errors on both Neovim endpoints. (Tests Batch 1, depends on T024) [Devon console components](contracts/base-ui-api.md#2-devon-console-components)
- [ ] T038 [P] [US4] Add `--ui` (`tests/ui_spec.lua`) and `--standalone` to `tests/run.sh`. Run `tests/fixtures/standalone_console.lua` in `-u NONE -i NONE --noplugin` with empty `XDG_*` roots and Azalea absent from `runtimepath`, loading only the locked Devon checkout and fixture. (Tests Batch 1, depends on T002, T004) [Delivery order](plan.md#delivery-slices--ci-sequencing)
- [ ] T039 [US4] Author `tests/ui_spec.lua` on both Neovim endpoints. Cover stable tree expansion and selection after refresh, disposable global `VimResized` and `pane_rebind`, `g?` help preserving `?`, UTF-8 byte-range table updates for ASCII/CJK/combining marks/emoji, exact row-ID actions after reorder, `/` search, `yy` and `"+y` copying, and owned vs borrowed buffers. Verify bounded log streaming during `mini.input`, `fzf-lua` `vim.ui.select` both on Escape cancellation delivering `(nil, nil)` exactly once AND on item selection delivering exact `(item, idx)` once, and `devon_prompt` filtering with immediate `cancel()`, no `E565`, no dropped fast input, and exactly-once completion. Verify Cancel-default confirmation, idempotent host setup and adapter flags, shared `ui.REQUIRED_DEVON_API_LEVEL` / `ui.REQUIRED_DEVON_FEATURES` capability validation (`ui.check_devon()`), concurrent progress fallback, and `nvim_eval_statusline` rendering `"50% done"` without `E539`. Run the fixture inside Azalea and verify shared styling and progress. Assert all five component-anchored `OK Base UI:` readiness lines (`OK Base UI: devon.nvim` carrying `api_level` on that exact line, `OK Base UI: mini.input`, `OK Base UI: fzf-lua vim.ui.select`, `OK Base UI: devon table`, `OK Base UI: devon status`) and zero `WARNING`/`ERROR Base UI:` lines. Include two negative mixed-report fixtures that MUST fail the Devon readiness assertion: (1) nine-pin checkout reports `OK devon.nvim` while `Base UI: devon.nvim` warns and the other four readiness checks pass; and (2) `WARNING Base UI: devon.nvim incompatible capability` paired with `OK Base UI: devon status (devon.nvim api_level=1)` so tokens in another component's `OK Base UI:` line never satisfy `devon.nvim`. (depends on T032, T036) [Base UI contract](contracts/base-ui-api.md) · [Health contract](contracts/health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea)

### Implementation for User Story 4

- [ ] T040 [US4] Implement `lua/azalea/ui/theme.lua` with `AzaleaUiThemeConfig.border` (`"rounded"`), `AzaleaUiThemeConfig.help_key` (`"g?"`), `AzaleaUiThemeConfig.icons` (ASCII or opt-in glyphs), and `AzaleaUiThemeConfig.highlights` (`Devon*` semantic links for `catppuccin-mocha` and a readable native `default` fallback). (depends on T005) [Theme model](data-model.md#42-azaleauithemeconfig-luaazaleauithemelua)
- [ ] T041 [US4] Complete `lua/azalea/ui/init.lua` with `ui.theme`, `ui.REQUIRED_DEVON_API_LEVEL`, `ui.REQUIRED_DEVON_FEATURES`, `ui.check_devon()`, `HostUiBridgeState.initialized`, `HostUiBridgeState.register_ui_input`, and `HostUiBridgeState.register_ui_select`. Validate Devon through the shared `ui.check_devon()` contract (also consumed by `lua/azalea/health.lua` check 7), call `devon.setup()` once with the theme and `on_status_change` redraw callback, register the default-on Core `mini.input` and `fzf-lua` (`{ no_hide = true }`) adapters, and delegate `ui.notify(...)` and `ui.status(opts?)` to Devon. Leave global `vim.o.winborder` unset. (depends on T010, T016, T040) [Host bridge contract](contracts/base-ui-api.md#1-module-surface-requireazaleaui)
- [ ] T042 [US4] Complete Base UI integration in `lua/azalea/plugins/ui.lua`. Keep the pinned Devon spec loadable, wire the `mini.statusline` segment to `ui.status({ escape_statusline = true })`, and keep global prompt registration and Devon setup in the host bridge. (depends on T035, T041) [Host bridge contract](contracts/base-ui-api.md#1-module-surface-requireazaleaui)

**Checkpoint (Base UI Gate)**: `NVIM_BIN=... sh tests/run.sh --ui` (including `:checkhealth azalea` check 7 `OK` Base UI readiness assertions), `NVIM_BIN=... sh tests/run.sh --standalone` (zero-Azalea `FR-014` isolation), and `NVIM_BIN=... python3 tests/pty_osc52_spec.py` (OSC 52 + PTY resize) all pass on both Neovim `0.12.0` and `0.12.6`.

---

## Phase 7: User Story 5 - Per-Machine Personalization, Safe Appearance Gating, and Scope Boundaries (Priority: P3 — Slice 3 Completion)

**Goal**: Complete per-machine personalization gating (`catppuccin` provider enablement and explicit-load RGB colorscheme application, non-Catppuccin colorschemes applied on both truecolor and low-color terminals, ASCII vs glyph `icon_style`, explicit-only `autoformat = false`, all 17 default-off `features.*` and 3 default-off `tools.*`, and project/host toolchain override verification without `PATH` mutation).

**Independent Test**: Run `NVIM_BIN=... sh tests/run.sh --core` across truecolor and low-color terminals with absent `local.lua`, `colorscheme = "catppuccin-latte"`, `colorscheme = "habamax"` (verifying `catppuccin` spec disabled AND `"habamax"` applied even on low-color terminals with `"default"` fallback only on load error), malformed/mixed-validity `local.lua` (syntax error, nested missing `require`, wrong-type container, partial `cpp_lsp` record), `icon_style = "glyph"`, future Tier-2/Tier-3 switches remaining inert, and explicit host/project executable bindings keeping `vim.env.PATH` unchanged.

### Tests for User Story 5 (Author First — Expected to Fail Before Implementation)

- [ ] T043 [US5] Add provisioned US5 personalization & appearance-gating tests to `tests/core_spec.lua` (`AZALEA_TEST_SUITE=core`) verifying on `0.12.0` and `0.12.6`: truecolor vs low-color startup with absent `local.lua`; `catppuccin-latte` keeping provider enabled vs `habamax` disabling `catppuccin` AND applying `habamax` on both truecolor and low-color terminals (falling back to `default` only on scheme error); `icon_style` (`"ascii"` vs `"glyph"`); `autoformat == false`; all 17 `features.*` and 3 `tools.*` defaulting to `false` with future switches staying inert; malformed/nested-`require`/wrong-type-container/atomic-`cpp_lsp`/mixed-validity `local.lua` diagnostics; unprovisioned startup skipping `lazy.load` in the colorscheme hook cleanly; and explicit `projects`/`toolchains` bindings preserving `vim.env.PATH` (depends on T033)

### Implementation for User Story 5

- [ ] T044 [P] [US5] Implement RGB truecolor-gated colorscheme activation in `lua/azalea/core/autocmds.lua`: guard `require("lazy").load({ plugins = { "catppuccin" } })` on `vim.g.azalea_provisioned == true` so unprovisioned launches emit zero secondary errors; when `colorscheme` is `nil` or matches `^catppuccin`, load `catppuccin` and apply on confirmed truecolor (`VimEnter` or `OptionSet` with `pattern = "termguicolors"`) while keeping `default` on low-color terminals; when `colorscheme` is any other non-empty string (e.g. `"habamax"`), apply the requested scheme on both truecolor and low-color terminals (falling back to `default` only on error) per [contracts/local-config-schema.md](contracts/local-config-schema.md#3-colorscheme-provider-gating-rule) (Impl Batch; depends on T028, T043)
- [ ] T045 [P] [US5] Enforce `catppuccin` spec `enabled` gating (`colorscheme == nil` or `^catppuccin`), `mini.icons` `icon_style` (`"ascii"` default vs `"glyph"` opt-in), and inert default-off `features.*` / `tools.*` scope boundaries in `lua/azalea/plugins/ui.lua` per [contracts/local-config-schema.md](contracts/local-config-schema.md#2-canonical-schema--defaults) (Impl Batch; depends on T042, T043)

**Checkpoint (Slice 3 Gate)**: `NVIM_BIN=... sh tests/run.sh --core` passes all US2, US3, and US5 tests on both Neovim `0.12.0` and `0.12.6`, completing Slice 3 (Phases 4–7 / US2–US5).

---

## Phase 8: Polish, Full Orchestration & Cross-Cutting Verification (Slice 4)

**Purpose**: Complete end-to-end test orchestration, wire full automated suites and Oil/health smoke checks into CI, synchronize bilingual documentation, verify constitutional guardrails (including `specify integration status`), and execute full tiered validation per [quickstart.md](quickstart.md).

- [ ] T046 Finalize full offline test orchestrator in `tests/run.sh` adding `--install` and default full-suite orchestration (populating a shared local `--plugin-cache` bare mirror once from staged/synthetic repos and executing `--unit`, `--core`, `--ui`, `--standalone`, and `unshare -rn` `tests/install_spec.sh` with `NVIM_BIN` and `GIT_BIN` support) per [plan.md](plan.md#delivery-slices--ci-sequencing) (depends on T022, T038, T039, T044, T045)
- [ ] T047 Wire full `tests/run.sh`, dual-endpoint `tests/pty_osc52_spec.py` (`0.12.0` and `0.12.6`), and Oil + `:checkhealth azalea` (including Base UI check 7 assertions) smoke modes into `.github/workflows/ci.yml` per [plan.md](plan.md#delivery-slices--ci-sequencing) and [quickstart.md](quickstart.md#4-network-isolated-post-vimenter-startup-oil--health-smoke-both-endpoints) (depends on T015, T037, T046)
- [ ] T048 Update bilingual documentation pairs (`README.md` / `README.zh-CN.md`, and `docs/ROADMAP.md` / `docs/ROADMAP.zh-CN.md` status wording if needed) in parity so v0.1 implementation status, quickstart commands, and milestone notes match the shipped code per [constitution.md](../../.specify/memory/constitution.md#development-workflow--quality-gates) (depends on T047)
- [ ] T049 Run `stylua --check .`, per-file `sh -n` across `install.sh`, `tests/run.sh`, `tests/install_spec.sh`, and `.githooks/*`, both tracked-file checks in `.githooks/pre-commit`, and `git diff --check`. Verify all tracked Markdown and working-tree specs for relative links and anchors, UTF-8, LF and one final newline, and confirm `specify integration status` reports `OK` with zero managed-file collisions. (depends on T048) [Static checks](quickstart.md#2-static--guardrail-checks) · [Constitution](../../.specify/memory/constitution.md#development-workflow--quality-gates)
- [ ] T050 Execute full tiered validation (`tests/run.sh`, `tests/install_spec.sh`, `tests/pty_osc52_spec.py`, and smoke checks in `specs/001-v01-foundation/quickstart.md`) on both Neovim `0.12.0` and `0.12.6` (plus Git `2.17` and `2.50` when available) and report Offline Headless, PTY / OSC 52, and Live LSP / External Frontend (unavailable in v0.1) results separately (depends on T049)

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
  └── Phase 2 (Foundational — Slice 1: manifest, lock [T004 after Devon v0.1.0], config, core, lazy, specs, --unit tests)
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
  - Batch 1 (`T003`, `T004`, `T005`, `T006`, `T007`) — 5 distinct files. T004 starts after the external Devon release prerequisite. The other tasks can start independently.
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
- T004 lazy-lock.json (after the Devon v0.1.0 release)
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
- Each of the 44 Azalea-owned model fields is cited by `Entity.field` in its implementing task. Devon owns its shared view types and five status-entry fields. [Data model](data-model.md)
- Scope buffer-local `nvim_create_autocmd` calls with `buffer` alone on both Neovim `0.12.0` and `0.12.6`. Leave global `vim.o.winborder` unset at `""`. Keep `vim.env.PATH` and the shipped `lazy-lock.json` immutable.
- Keep `local.lua`, backups, runtime logs (`.nvimlog`, `nvim.log`), and machine-specific paths out of Git per [AGENTS.md](../../AGENTS.md).
