# Phase 1 Data Model: Azalea v0.1 Foundation

**Feature**: [spec.md](spec.md) | **Research**: [research.md](research.md) | **Date**: 2026-12-02

---

## 1. Plugin Manifest & Shipped Lock (`Baseline Component Manifest`)

Two separated, read-only artifacts establish repository identity and pinned revisions without duplication:

### 1.1 `PluginManifestEntry` (`lua/azalea/plugin_manifest.lua`)

| Field | Type | Constraints | Description |
| --- | --- | --- | --- |
| `name` | `string` | Required, unique, non-empty, matches `lazy-lock.json` key | Canonical directory/lock key (e.g., `"catppuccin"`, `"devon.nvim"`) |
| `repo` | `string` | Required, `^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$` | Upstream Git repository identifier (URL derived as `https://github.com/<repo>.git`) |
| `tier` | `"core" \| "tier2" \| "tier3"` | Required | Product-wide matrix tier per [docs/PRD.md](../../docs/PRD.md#plugin-matrix) |
| `release` | `"v0.1" \| "v0.2" \| "v0.3"` | Required | Milestone introducing runtime provisioning; v0.1 default install verifies all entries with `tier == "core"` and `release == "v0.1"` (9 entries) |
| `branch` | `string` | Required (`"main"` or `"master"`) | Upstream tracking branch matching `lazy-lock.json` |
| `feature_flag` | `string \| nil` | Optional; required when `tier ~= "core"` | Corresponding boolean key under `local.lua` (`features.*` or `tools.*`) |

### 1.2 `LockfileEntry` (`lazy-lock.json`)

Standard `lazy.nvim` top-level JSON object keyed by `name`:

| Field | Type | Constraints | Description |
| --- | --- | --- | --- |
| `branch` | `string` | Required, matches `PluginManifestEntry.branch` | Expected branch name |
| `commit` | `string` | Required, `^[0-9a-f]{40}$` | Exact 40-char peeled Git commit SHA (annotated tag objects forbidden) |

**Validation Rules**:
- Every entry selected for installation MUST exist in both `plugin_manifest.lua` and `lazy-lock.json`.
- Duplicate `name` values fail validation immediately before any fetch.
- Unselected Tier-2/Tier-3 entries and future-release (`v0.2`/`v0.3`) entries MAY be absent from disk and from v0.1 staging verification.

---

## 2. Installation Backup, Published Inventory & Contention Lock (`Installation Backup Record`)

Stored strictly outside the repository checkout at `${AZALEA_BACKUP_ROOT:-$XDG_STATE_HOME/azalea-backups}/<id>/` where `<id>` matches `YYYYMMDDTHHMMSSZ-<pid>-<seq>`.

### 2.1 Backup Directory Layout

```text
<backup-root>/<id>/
├── status                  # State marker: creating | ready | restoring | restored
├── manifest.tsv            # Format-v1 percent-encoded prior destination records + SHA-256 digests
├── parents.tsv             # Format-v1 percent-encoded ancestor dirs newly created by this install
├── published.tsv           # Format-v1 percent-encoded full filesystem & .git inventory of published destinations
├── swap.tsv                # Format-v1 percent-encoded journal of pre-reserved exclusive swap containers & phases
├── checksums.sha256        # Integrity manifest covering manifest.tsv, parents.tsv, published.tsv & archived payloads
└── archive/
    ├── config/             # Archived prior $XDG_CONFIG_HOME/$A (when dir or file)
    └── lazy/<name>/        # Archived prior $XDG_DATA_HOME/$A/lazy/<name> (when present)
```

**Reversible Path & Text Encoding (`format_version=1`)**:
- All TSV files begin with a header line `# format_version=1` followed by tab-delimited columns.
- Every path and symlink-target field is percent-encoded for `%`, `\t`, `\n`, `\r`, and control bytes (`%25`, `%09`, `%0A`, `%0D`, etc.), guaranteeing lossless round-trip encoding for paths and symlink targets containing spaces, tabs, newlines, backslashes, or arbitrary UTF-8 bytes.

### 2.2 `BackupDestinationRecord` (`manifest.tsv` rows)

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `order` | `integer` | Strictly increasing (`1..N`) | Publication order; restore executes strictly in reverse (`N..1`) |
| `role` | `"config" \| "plugin"` | Required | Managed destination class |
| `target_path` | `string` | Percent-encoded absolute path (ancestor dir roots resolved via `pwd -P`, final leaf symlink identity preserved), no `..`, disjoint from source/backup/protected state/lock/staging | Exact managed destination path (`$XDG_CONFIG_HOME/$A` or `$XDG_DATA_HOME/$A/lazy/<name>`) |
| `prior_kind` | `"absent" \| "dir" \| "file" \| "symlink"` | Required; checked via `-L` first so dangling links classify as `"symlink"` | Pre-install filesystem state |
| `prior_link_target` | `string` | Percent-encoded; non-empty iff `prior_kind == "symlink"` | Exact raw `readlink` target text (including relative or dangling targets) |
| `archive_relpath` | `string` | Percent-encoded; non-empty iff `prior_kind` is `"dir"` or `"file"` | Relative path under `archive/` verified for kind and integrity before publication/restore |
| `archive_sha256` | `string` | `^[0-9a-f]{64}$` iff `prior_kind` is `"dir"` or `"file"`, else `"-"` | Deterministic SHA-256 digest of archived file bytes or canonical archived directory tree manifest (detects truncation/corruption) |

### 2.3 `CreatedParentRecord` (`parents.tsv` rows)

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `order` | `integer` | Strictly increasing (`1..M`, shallowest to deepest) | Creation order of every ancestor directory newly created above managed leaves (e.g., `$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`, `$XDG_DATA_HOME/$A`, `$XDG_DATA_HOME/$A/lazy`) |
| `dir_path` | `string` | Percent-encoded canonical absolute path, strictly outside protected state/cache | Allowed candidate for empty-only `rmdir` pruning in reverse order during `--restore` |

### 2.4 `PublishedEntryRecord` (`published.tsv` rows)

Recorded from verified staging **before** live `Publish` mutates destinations so `--restore` (including recovery from partial publication, interrupted swaps, or interrupted restores) detects ANY user-added file (including `.gitignore`-ignored files), user edit, or user-created Git state inside BOTH copy-mode config AND plugin directories:

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `role` | `"config" \| "plugin"` | Required | Managed destination owning this entry |
| `dest_path` | `string` | Percent-encoded canonical-ancestor destination path | Matches `BackupDestinationRecord.target_path` |
| `published_kind` | `"symlink" \| "dir" \| "git_checkout"` | Required | Published top-level destination type (`symlink` for symlink-mode config, `dir` for copy-mode config, `git_checkout` for each plugin checkout) |
| `rel_path` | `string` | Percent-encoded (`"."` for top-level entry; full recursive tree paths for BOTH copy-mode config and every plugin checkout, including `.git` metadata entries) | Exact relative path within the published destination (never filtered by `.gitignore`) |
| `entry_kind` | `"file" \| "symlink" \| "dir" \| "git_head" \| "git_refs"` | Required | Kind of the published filesystem or Git metadata entry |
| `expected_digest_or_target` | `string` | SHA-256 hex (for `file` and canonical `git_refs` snapshot), percent-encoded `readlink` target (for `symlink`), 40-char `HEAD` SHA (for `git_head`), or `"-"` (for `dir`) | Reference fingerprint checked across the full on-disk tree and `.git` state during restore preflight |

### 2.5 Hierarchical Kernel-Released Contention Lock, Exclusive Swap Containers & Lifecycle State Machine

- **One destination-derived hierarchical kernel-released lock namespace (intention locks + mutation-bound FDs)**:
  - Fixed host-local per-user lock root: **`/tmp/azalea-locks-uid-<uid>/`** (mode `0700`, verified UID-owned regular directory, never a symlink; NOT parameterized by caller environment variables such as `XDG_STATE_HOME`, `XDG_RUNTIME_DIR`, or `TMPDIR`, so no two callers on the same host can diverge onto separate locks for the same destination).
  - Exclusive target sets (symmetric across install and restore):
    - `--install`: canonicalized identities for `$XDG_CONFIG_HOME/$A` (config leaf), `$XDG_DATA_HOME/$A/lazy` (plugin parent), AND **every selected plugin destination leaf** `$XDG_DATA_HOME/$A/lazy/<name>` (derived from `plugin_manifest.lua` in Phase A).
    - `--restore <id>`: canonicalized identities for the backup `<id>` directory, **every destination leaf recorded in `manifest.tsv`**, AND the recorded plugin parent directory.
  - Hierarchical ancestor locking (prevents exact-leaf AND nested ancestor/descendant races while allowing disjoint siblings):
    - Acquire **EXCLUSIVE `flock -x -n`** on every path `P` in the exclusive target set, AND **SHARED (intention) `flock -s -n`** on every strict non-root ancestor directory of `P` (upgrading any path appearing in both sets to `flock -x -n`).
    - Sort all unique canonical lock paths lexicographically (`LC_ALL=C sort -u`) before opening regular lock files `/tmp/azalea-locks-uid-<uid>/<sha256>.lock` (rejecting symlinks; **never unlinking lock files** so inodes remain stable across contenders). On contention, close all held FDs immediately (atomic kernel release) and exit `5`.
  - Subprocess FD lifecycle:
    - Close ALL held lock FDs in **probe, verification, and staging children** (`nvim`, `git`, `sha256sum`, temp copies) via `FD_CLOEXEC` / explicit `fd>&-` before `exec`, so `SIGKILL` during probing or staging releases every lock immediately.
    - Keep relevant held lock FD(s) inherited by **live-mutation children** (`mv`, `ln`, `rm`, `rmdir` mutating live `D`, swap containers `W`, or backup `status`) so the kernel keeps those locks held until every in-flight live mutation completes.
- **Confirmed-acquisition same-filesystem swap containers, `prior_kind`-aware branches & ordered teardown (`swap.tsv`)**:
  - **Acquisition**: Generate unique path `W = "<parent(D)>/.azalea-swap-<id>-<order>-<nonce>"`, verify `[ ! -e "$W" ] && [ ! -L "$W" ]`, append `(order, target_path, W, op, nonce, phase=reserving)` to `swap.tsv`, then run atomic `mkdir -m 0700 "$W"`. On `EEXIST` or error, append `phase=aborted` and exit `4` without modifying `W`. Only after `mkdir` succeeds: write `W/.azalea-slot` (`backup_id`, `order`, percent-encoded `target_path`, `op`, `nonce`) and advance `phase`: `reserving -> acquired -> staging -> swapping -> cleanup -> done` (or `reserving -> aborted`).
  - **Execution branches**:
    - `op == "install"`: stage `W/new` (`phase=staging`), then (`phase=swapping`) move `D -> W/old` (if `D` exists) and `W/new -> D` (rolling back `W/old -> D` on failure), then `phase=cleanup`.
    - `op == "restore"`, **`prior_kind == "absent"` (removal-only branch)**: skip `W/restore`; in `phase=swapping`, move verified published `D -> W/old` (if `D` exists), leaving `D` absent, and advance directly to `phase=cleanup` (never running `mv W/restore D`).
    - `op == "restore"`, **`prior_kind` in `{"dir", "file"}` (archive replacement branch)**: stage & verify `W/restore` from verified `archive/<archive_relpath>` (+ compatible additions if `prior_kind == "dir"`) in `phase=staging`, then in `phase=swapping` move `D -> W/old` (if `D` exists) and `W/restore -> D` (rolling back `W/old -> D` on failure), then `phase=cleanup`.
    - `op == "restore"`, **`prior_kind == "symlink"` (symlink replacement branch)**: recreate `W/restore` directly via `ln -s -- "$decoded_prior_link_target" "$W/restore"` from `manifest.tsv`'s decoded `prior_link_target` (no `archive/` payload exists) and verify raw `readlink "$W/restore"` matches byte-for-byte (handling relative and dangling targets), then in `phase=swapping` move `D -> W/old` (if `D` exists) and `W/restore -> D` (rolling back `W/old -> D` on failure), then `phase=cleanup`.
  - **Ordered teardown**: Record `phase=cleanup` in `swap.tsv` (and `W/.azalea-slot`) BEFORE deleting any child of `W`. Remove payload children first (`rm -rf "$W/old" "$W/new" "$W/restore"`), keeping `W/.azalea-slot` until every payload child is gone; ONLY THEN run `rm -f "$W/.azalea-slot"`, run `rmdir "$W"`, and mark `phase=done`.
  - **Phase- and `op`-aware recovery in `--restore <id>`**: Inspect ONLY exact `W` paths journaled in `swap.tsv`:
    - `W` absent on disk: mark `phase=cleanup` rows `phase=done`; ignore `reserving`/`aborted` cleanly.
    - `W` present on disk **without** valid matching `W/.azalea-slot` (empty or non-empty, ANY phase): NEVER delete (because `(st_dev, st_ino)` can be recycled immediately after `rmdir` + `mkdir`) — preserve `W` untouched and exit `4`.
    - `W` present with valid `W/.azalea-slot` matching `swap.tsv` (`backup_id`, `order`, `target_path`, `op`, `nonce`) and ONLY allowed children `{.azalea-slot, new, old, restore}` (else exit `4`, preserving unknown contents):
      - `phase == cleanup`: resume ordered teardown (`rm -rf "$W/old" "$W/new" "$W/restore"`, then `rm -f "$W/.azalea-slot"`, then `rmdir "$W"`, `phase=done`).
      - `op == "install"` (`acquired`/`staging`): verify `D` against `manifest.tsv`, discard partial/complete `W/new` via `phase=cleanup`.
      - `op == "install"` (`swapping`): pre-first-rename (`W/old` absent, `D` matches `manifest.tsv` including `absent`, `W/new` present) -> verify `D` against `manifest.tsv` and discard `W/new` via `phase=cleanup`; between-renames (`D` absent, `W/old` present) -> validate `W/old` against `manifest.tsv`, restore `D`, discard `W/new` via `phase=cleanup`; post-second-rename (`D` matches `published.tsv`, `W/new` absent) -> validate `D` (and `W/old` if present), proceed with restoring `D` to prior state, then `phase=cleanup`.
      - `op == "restore"` (`acquired`/`staging`): validate intact `D` against `published.tsv` (+ permitted additions), discard any incomplete `W/restore`, rebuild `W/restore` (from `archive/` or `prior_link_target` when `prior_kind ~= "absent"`), and continue to `swapping -> cleanup`.
      - `op == "restore"` (`swapping`): for `prior_kind == "absent"` with `D` absent and `W/old` matching `published.tsv`, proceed straight to `phase=cleanup`; for `prior_kind ~= "absent"` before first rename (`D` matches `published.tsv`), rebuild/verify `W/restore` and swap; between renames (`D` absent, `W/old` matches `published.tsv`, `W/restore` passes unified per-entry merge validation for `"dir"` [verifying every archived entry including shared paths like `local.lua`, preserving compatible additions like `notes.txt`, rejecting leftover published-only entries, AND verifying every compatible addition in `W/old` matches `W/restore` in kind and SHA-256 / raw `readlink` target — else exit `4` preserving `W/old`], exact `archive_sha256` for `"file"`, or raw `readlink` for `"symlink"`), complete `mv "$W/restore" "$D"` -> `phase=cleanup`; after second rename (`D` present passing that exact same per-entry merge + `W/old`-parity / `archive_sha256` / `readlink` check, `W/restore` absent), validate restored `D` (and `W/old` if present) and proceed directly to `phase=cleanup`.
- **Lifecycle state machine**:
  - `Check`: `ValidateTMPDIR -> CreateAndValidateWorkdir -> PhaseAProbe (write-free: NVIM_LOG_FILE=/dev/null + disjoint temp XDG) -> PhaseBToolBindingCheck (read-only against --source local.lua when --symlink is passed, else installed Azalea copy local.lua or defaults) -> Report` (acquires no locks, writes zero live files).
  - `Install`: `ValidateTMPDIR -> CreateAndValidateWorkdir -> PhaseAProbe (write-free, profile-independent; reads manifest leaf names) -> AcquireLocks (hierarchical -s ancestors / -x targets, sorted flock -n) -> LiveOverlapCheck -> SnapshotModeProfile (under lock: installed Azalea copy local.lua for copy mode excluding --source; --source local.lua for --symlink mode) -> PhaseBToolBindingValidation (toolchains.resolve against that exact mode profile, lock FDs closed in probe child) -> Stage (lock FDs closed in git/cp staging children) -> VerifyPass1Clean -> VerifyPass2ExactTargetProfile -> BackupCreate (creating -> manifest/parents/published/checksums -> ready) -> PublishSwap (pre-journal swap.tsv -> atomic mkdir W -> W/old & W/new swap -> ordered phase=cleanup teardown with live-mutation children inheriting lock FDs) -> ReleaseLocks`.
  - `Restore`: `ParseBackupPathsReadOnly (pure POSIX sh/awk read of manifest.tsv & parents.tsv with ZERO temp files or Neovim launch) -> ValidateTMPDIR (against ALL backup-recorded destinations + current env) -> CreateAndValidateWorkdir -> PhaseAProbe (write-free) -> AcquireLocks (hierarchical -s ancestors / -x backup dir + all backup-recorded leaves + plugin parent, sorted flock -n) -> RevalidateBackupUnderLock (re-read & verify status in {ready, restoring}, targets, payload kinds & checksums.sha256) -> LiveOverlapCheck -> PreflightAllDestinations (full-tree + .git inventory & op-aware swap.tsv validation across EVERY target before first mutation; across BOTH status == ready AND status == restoring, manifest.tsv alone is decisive for any leaf with NO op=install row in swap.tsv — skip exact prior match, reject every mismatch including a published-only symlink before mutating any destination; on status == restoring retry for leaves WITH an op=install row, already-restored leaves matching manifest.tsv — using the unified per-entry merge validator for prior_kind == "dir" that verifies every archived entry including shared paths like local.lua, preserves compatible additions, rejects leftover published-only entries, and verifies W/old compatible-addition parity before cleanup — are skipped cleanly while pending leaves validate against published.tsv/swap.tsv) -> MarkRestoring -> ReverseRestoreSwap (pre-journal swap.tsv -> atomic mkdir W -> op-aware interrupted-swap & phase=cleanup recovery -> ordered teardown with live-mutation children inheriting lock FDs) -> PruneEmptyCreatedParents (parents.tsv only) -> MarkRestored -> ReleaseLocks`.
- **Failure invariants**:
  - Any error prior to `PublishSwap` leaves live destinations untouched.
  - Any error or interruption during `PublishSwap` or `ReverseRestoreSwap` (before `D -> W/old`, between `D -> W/old` and `W/<staged> -> D`, or during `phase=cleanup`) leaves `swap.tsv` + `W/.azalea-slot` recoverable via `--restore <id>` using the exact `op`-selected inventory.
  - Any conflict, unrecognized occupancy, or unexpected entry inside `W` leaves ALL live destinations and unknown contents untouched and backup intact for retry after remediation.
  - Interrupted `--restore` (`status == restoring`) is safely retryable after every rename boundary via `--restore <id>`.

---

## 3. Local Override Profile (`LocalOverrideConfig`) & Executable Resolution

Loaded once by `lua/azalea/config.lua` from gitignored `lua/azalea/local.lua` (optional; absence checked before loading via runtimepath inspection).

| Field | Type | Default | Validation Unit & Rule |
| --- | --- | --- | --- |
| `colorscheme` | `string \| nil` | `nil` (resolves to `"catppuccin-mocha"` on confirmed RGB) | Scalar; non-empty string or `nil`; `nil` or `^catppuccin` keeps `catppuccin/nvim` enabled |
| `icon_style` | `"ascii" \| "glyph"` | `"ascii"` | Scalar enum; invalid values fall back to `"ascii"` with warning |
| `autoformat` | `boolean` | `false` | Scalar boolean only |
| `largefile` | `table` | `{ max_bytes = 1048576, max_lines = 25000 }` | Container type validated as unit before fields; `max_bytes` & `max_lines` validated per field as positive integers |
| `features` | `table<string, boolean>` | All `false` (17 keys per [docs/PRD.md](../../docs/PRD.md#local-configuration)) | Container validated as unit before fields; boolean per known key (`osc52_bidirectional` active in v0.1, others stored & inert) |
| `tools` | `table<string, boolean>` | All `false` (`octo`, `leetcode`, `lazygit`) | Container validated as unit before fields; boolean per known key |
| `toolchains` | `table<string, string>` | `{}` | Container validated as unit before entries; non-empty string path per tool key; never mutates `vim.env.PATH` |
| `projects` | `table<string, ProjectOverride>` | `{}` | Container validated as unit; keyed by canonical root; each structured binding (e.g. `cpp_lsp = { server, cmd, args? }`) validated atomically as one record |

### 3.1 `ExecutableResolutionResult` (`lua/azalea/core/toolchains.lua`)

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` | Logical tool identifier (e.g., `"fzf"`, `"rg"`, `"fd"`, `"git"`) |
| `status` | `"ok" \| "broken" \| "missing"` | `"ok"` when resolved & executable; `"broken"` when an explicit `projects` or `toolchains` binding is non-executable (halts fallback); `"missing"` when absent from all tiers |
| `source` | `"project" \| "toolchains" \| "managed" \| "host_path" \| "none"` | Winning or failing resolution tier |
| `path` | `string \| nil` | Resolved executable path (or broken explicit path) |
| `managed_tier` | `"not_provisioned_in_v0.1" \| "verified"` | Explicit reporting of REQ-TOOL-01 managed-artifact tier |
| `error` | `string \| nil` | Actionable diagnostic when `status ~= "ok"` |

---

## 4. Base UI Host Bridge & Devon Models

### 4.1 Devon Models

Devon owns `DevonRowSpec`, `DevonTreeNode`, and `DevonStatusItem`. Clients pass stable backend IDs in rows and nodes. Devon uses display width for layout and exact UTF-8 byte ranges from the final rendered line for highlights and cell updates. Devon manages buffer ownership, row indexes, and status state. [Toolkit types](../../docs/UI_TOOLKIT_DESIGN.md#51-核心共享类型约定)

### 4.2 `AzaleaUiThemeConfig` (`lua/azalea/ui/theme.lua`)

| Field | Type | Description |
| --- | --- | --- |
| `border` | `string` | `"rounded"` for visible Devon floats. Devon uses explicit `"none"` for structural floats. |
| `help_key` | `string` | `"g?"` in Devon console buffers, preserving `?` for native reverse search. |
| `icons` | `table` | Host icon style with ASCII defaults and opt-in glyphs. |
| `highlights` | `table` | `Devon*` semantic highlight links for `catppuccin-mocha` with a readable native `default` fallback. |

### 4.3 `HostUiBridgeState` (`lua/azalea/ui/init.lua`)

| Field | Type | Description |
| --- | --- | --- |
| `initialized` | `boolean` | Starts `false` and guards host initialization so only one successful setup configures Devon. |
| `register_ui_input` | `boolean` | Defaults to `true` and enables Core `mini.input` for global `vim.ui.input`. |
| `register_ui_select` | `boolean` | Defaults to `true` and enables Core `fzf-lua` for global `vim.ui.select` with `{ no_hide = true }`. |

The bridge checks Devon's API level and capabilities, then passes the host theme and `on_status_change` callback to `devon.setup()`. The callback requests a `mini.statusline` redraw. [Host bridge contract](contracts/base-ui-api.md)

---

## 5. Status Progress Entry (`StatusProgressEntry`)

Each progress entry is a Devon-owned `DevonStatusItem`. The host reads the shared MRU slot through `ui.status(opts?)` and sends updates through `ui.notify(...)`. [Toolkit status contract](../../docs/UI_TOOLKIT_DESIGN.md#56-并发进度槽通知委托与安全复制)

| Field | Type | Constraints | Description |
| --- | --- | --- | --- |
| `key` | `string` | Required for progress, namespaced as `"<client>:<op>"` for clients | Updates replace the entry for that key. Notifications without a key go to the one-shot sink. |
| `text` | `string` | Devon sanitizes `\r` and `\n` and truncates to a display-width budget when rendering. | The statusline requests literal `%` escaping via `escape_statusline = true`. |
| `level` | `integer` | A resolved `vim.log.levels.*` severity | Completed warnings and errors also reach the one-shot notification sink. |
| `done` | `boolean` | `false` for running entries, `true` for completed ones | Terminal entries clear after `clear_after_ms`, defaulting to 3,000 ms. |
| `updated_at` | `integer` | Monotonic timestamp in milliseconds | Devon displays the most recently updated active entry with a `(+N)` count when other entries are active. |
