# Phase 1 Data Model: Azalea v0.1 Foundation

**Feature**: [spec.md](spec.md) | **Research**: [research.md](research.md) | **Date**: 2026-12-02

---

## 1. Plugin Manifest & Shipped Lock (`Baseline Component Manifest`)

Two separated, read-only artifacts establish repository identity and pinned revisions without duplication:

### 1.1 `PluginManifestEntry` (`lua/azalea/plugin_manifest.lua`)

| Field | Type | Constraints | Description |
| --- | --- | --- | --- |
| `name` | `string` | Required, unique, single path component `^[A-Za-z0-9._-]+$` (rejecting `.`, `..`, and `/`), matches `lazy-lock.json` key | Canonical directory/lock key (e.g., `"catppuccin"`, `"devon.nvim"`) |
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
├── parents.tsv             # Format-v1 candidate ancestors missing at preflight
├── created/                # Per-order receipts for successful parent creation
├── published.tsv           # Format-v1 percent-encoded full filesystem & .git inventory of published destinations
├── refs/<order>            # Normalized plugin refs for interrupted cleanup, bound to the git_refs digest
├── swap.tsv                # Format-v1 percent-encoded journal of pre-reserved exclusive swap containers & phases
├── checksums.sha256        # Integrity manifest covering manifest.tsv, parents.tsv, published.tsv & archived payloads
└── archive/
    ├── config/             # Archived prior $XDG_CONFIG_HOME/$A (when dir or file)
    └── lazy/<name>/        # Archived prior $XDG_DATA_HOME/$A/lazy/<name> (when present)
```

**Reversible Path & Text Encoding (`format_version=1`)**:
- All TSV files begin with a header line `# format_version=1` followed by tab-delimited columns.
- Reject malformed escapes, NUL, noncanonical paths, unknown versions, duplicate records and inconsistent record counts before use. Only accept a single backup ID matching the format above. Validate all relative archive and inventory paths as contained, without traversing symlinks. Resolve recorded absolute paths again under lock and stop if the identities differ from the locked set.
- Every path and symlink-target field is percent-encoded for `%`, `\t`, `\n`, `\r`, and control bytes (`%25`, `%09`, `%0A`, `%0D`, etc.), guaranteeing lossless round-trip encoding for paths and symlink targets containing spaces, tabs, newlines, backslashes, or arbitrary UTF-8 bytes.

### 2.2 `BackupDestinationRecord` (`manifest.tsv` rows)

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `order` | `integer` | Strictly increasing (`1..N`) | Publication order; restore executes strictly in reverse (`N..1`) |
| `role` | `"config" \| "plugin"` | Required | Managed destination class |
| `target_path` | `string` | Percent-encoded absolute path (nearest existing physical ancestor resolved via `cd -P`/`pwd -P`, validated non-`.`/`..` missing suffix appended, final leaf symlink identity preserved), no `..`, disjoint from source/backup/protected state/lock/staging | Exact managed destination path (`$XDG_CONFIG_HOME/$A` or `$XDG_DATA_HOME/$A/lazy/<name>`) |
| `prior_kind` | `"absent" \| "dir" \| "file" \| "symlink"` | Required; checked via `-L` first so dangling links classify as `"symlink"`; special files (`FIFO`/socket/device) rejected with exit `4` | Pre-install filesystem state |
| `prior_link_target` | `string` | Percent-encoded; non-empty iff `prior_kind == "symlink"`; captured with a trailing sentinel byte so targets ending in `\n` round-trip losslessly | Exact raw `readlink` target text (including relative, trailing-newline, or dangling targets) |
| `archive_relpath` | `string` | Percent-encoded; non-empty iff `prior_kind` is `"dir"` or `"file"` | Relative path under `archive/` verified for kind and integrity before publication/restore |
| `archive_sha256` | `string` | `^[0-9a-f]{64}$` iff `prior_kind` is `"dir"` or `"file"`, else `"-"` | SHA-256 of a canonical inventory including the root entry. Each line holds encoded relative path, kind, and file digest plus mode, directory mode or raw encoded link target as in §2.4, separated by tabs and terminated by LF. Sort in `LC_ALL=C` order by encoded path. Verify modes even for a single archived file. |

### 2.3 `CreatedParentRecord` (`parents.tsv` rows)

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `order` | `integer` | Strictly increasing (`1..M`, shallowest to deepest) | Planned creation order of missing ancestors above managed leaves (e.g., `$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`, `$XDG_DATA_HOME/$A`, `$XDG_DATA_HOME/$A/lazy`) |
| `dir_path` | `string` | Percent-encoded canonical absolute path, strictly outside protected state/cache | Candidate for empty-only `rmdir` in reverse order during `--restore` |

Freeze `parents.tsv` before publication. Only after `status=ready`, create missing parents one at a time, shallowest first. For each successful atomic `mkdir`, atomically record its device and inode in `created/<order>` under the backup, keyed to that candidate. If `mkdir` reports an existing path, verify a real directory at the same canonical location and continue without a receipt. Otherwise stop on error. Under the mutation guard, prune a recorded strict ancestor only when the receipt matches the current non-symlink directory and it is still empty. Preserve unconfirmed, replaced and nonempty directories, including a crash between `mkdir` and receipt creation. Never prune a root, a managed leaf or a backup directory.

### 2.4 `PublishedEntryRecord` (`published.tsv` rows)

Recorded from verified staging **before** live `Publish` mutates destinations so `--restore` (including recovery from partial publication, interrupted swaps, or interrupted restores) detects ANY user-added file (including `.gitignore`-ignored files), user edit, file-mode (`chmod`) change, or user-created Git state inside BOTH copy-mode config AND plugin directories without false-positiving on harmless Git metadata refreshes:

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `role` | `"config" \| "plugin"` | Required | Managed destination owning this entry |
| `dest_path` | `string` | Percent-encoded canonical-ancestor destination path | Matches `BackupDestinationRecord.target_path` |
| `published_kind` | `"symlink" \| "dir" \| "git_checkout"` | Required | Published top-level destination type (`symlink` for symlink-mode config, `dir` for copy-mode config, `git_checkout` for each plugin checkout) |
| `rel_path` | `string` | Percent-encoded (`"."` for top-level entry; full recursive tree paths for copy-mode config and full working-tree paths outside `.git/` for plugin checkouts, never filtered by `.gitignore`) | Exact relative path within the published destination; special files (`FIFO`/socket/device) are rejected with exit `4` |
| `entry_kind` | `"file" \| "symlink" \| "dir" \| "git_head" \| "git_refs" \| "git_config" \| "git_index"` | Required | Kind of the published filesystem or protected Git state entry |
| `expected_digest_or_target` | `string` | `sha256=<hex>;mode=<octal>` (for `file`, tracking both bytes and POSIX mode bits), percent-encoded `readlink` target (for `symlink`), `mode=<octal>` (for `dir`), 40-char `HEAD` SHA (for `git_head`), SHA-256 of normalized refs with `refs/stash` absent (for `git_refs`), SHA-256 of `.git/config` (for `git_config`), or SHA-256 of normalized staged entries (for `git_index`) | Restore preflight checks the full working tree and protected `.git` state. It accepts ordinary index refreshes, object repacking and equivalent packed refs. Changed staged entries, user branches, tags, stashes, `.git/config` edits, unexpected files (including ignored files and files under `.git/`) or protected mode changes trigger exit `4`. |

During interrupted cleanup, compare surviving loose and packed references against the corresponding normalized snapshot in `refs/<order>`. Accept a subset only when the snapshot matches the original `git_refs` digest in `published.tsv`. For backups without this auxiliary directory, require the full digest whenever a reference set remains.

**Git-independent verification**. Use the same file-based inventory for staging and restore. Require a real `.git` directory, detached 40-hex `HEAD`, and the files ref backend. Read `packed-refs` ignoring comments and peeled `^` lines, overlay loose refs by full name, retain symbolic targets as `ref: <name>`, and reject a stash, malformed refs or unsupported layouts. Hash the C-sorted `name<TAB>value<LF>` stream. Compare `.git/config` by digest. For `.git/index`, compare staged paths, modes, blob IDs and flags, including conflict stages. Ignore cached file statistics, index file permissions, compression and derived extensions that can change during ordinary refreshes. For remaining protected metadata (including hooks, logs and exclude files), record ordinary path, kind, mode and content rows under `.git/`. Ignore only rebuildable index refreshes, object storage and equivalent ref packing. Reject unknown additions or changes outside these exceptions. Restore uses no Git executable, network or current plugin manifest.

If a published plugin still has a Git index and an earlier development backup has no `git_index` record for it, restore cannot verify staged changes. Stop with exit code `4`, retain the checkout and backup, and identify the missing baseline for manual recovery.

**Role-scoped `prior_kind == "dir"` merge policy**: Compatible non-colliding post-install user additions (e.g., `notes.txt` outside `archive/` and not published-only) are preserved ONLY for `role == "config"` when `prior_kind == "dir"`. For `role == "plugin"`, any unexpected file, mode change, or user Git state triggers an irreconcilable conflict (exit `4`) so plugin checkouts never silently drop or merge user changes.

For config directories, validate every published path before merging. Preserve only additional paths that can be copied without replacing a different archived entry or traversing a link. Shared parent directories may contain additions. A restored tree must contain every prior entry with its original kind, mode and contents or link target, no published-only paths, and all accepted additions unchanged. Reject conflicts before any live mutation. Compare additions again after moving the live directory to `W/old` and before cleanup.

### 2.5 Hierarchical Kernel-Released Contention Lock, Exclusive Swap Containers & Lifecycle State Machine

> **Authoritative Single Source**: This section is the canonical specification for locking, swap containers, recovery transitions, and exit/concurrency invariants. `research.md`, `contracts/installer-cli.md`, and `tasks.md` reference this table rather than duplicating transitions.

#### `SwapRecord` (`swap.tsv` rows)

| Column | Type | Constraints |
| --- | --- | --- |
| `order` | integer | Existing manifest order for this destination. |
| `target_path` | string | Exact encoded target for that order. |
| `W` | string | Encoded absolute sibling path derived from the backup ID, order and nonce below. |
| `op` | string | `install` or `restore`. |
| `nonce` | string | Fresh nonempty alphanumeric token per reservation, fixed throughout its transitions. |
| `phase` | string | `reserving`, `aborted`, `acquired`, `staging`, `swapping`, `cleanup` or `done`. |

Keep transition history append-only. Publish each complete journal update by same-directory atomic replacement. Reject invalid transitions, reused reservation identities and more than one unfinished swap per destination. Validate the exact path and marker before touching any swap contents. Only the last phase per reservation determines recovery. Never infer ownership from a filename alone.

- **Two-layer POSIX-compatible hierarchical kernel-released locking (`flock -o` outer chain + `flock -F` per-mutation guard)**:
  - Fixed host-local per-user lock root: **`/tmp/azalea-locks-uid-<uid>/`** (mode `0700`, verified UID-owned regular directory, never a symlink; NOT parameterized by caller environment variables such as `XDG_STATE_HOME`, `XDG_RUNTIME_DIR`, or `TMPDIR`, so no two callers on the same host can diverge onto separate locks for the same destination). Linux `flock(1)` is required in v0.1 (Linux x86-64 scope; macOS `v1.0` qualification will qualify a compatible lock backend).
  - **Why two layers (POSIX `/bin/sh` / `dash` compatibility)**: POSIX `sh` (`dash`) restricts shell redirections to single-digit FDs `0`–`9` (`exec 10>` fails with exit `127`). Instead of opening per-lock FDs inside the shell process, `install.sh` uses `flock(1)` CLI chaining (`-n -E 5`) which allocates kernel FDs inside the `flock` C process with zero shell FD ceiling.
  - Exclusive target sets (symmetric across install and restore):
    - `--install`: canonicalized identities for `$XDG_CONFIG_HOME/$A` (config leaf), `$XDG_DATA_HOME/$A/lazy` (plugin parent), AND every selected plugin destination leaf `$XDG_DATA_HOME/$A/lazy/<name>` (derived from `plugin_manifest.lua` in Phase A).
    - `--restore <id>`: canonicalized identities for the backup `<id>` directory, every destination leaf recorded in `manifest.tsv`, AND the recorded plugin parent directory.
  - **Layer 1 — Outer hierarchical lock chain (`flock -n -o -E 5`)**:
    - For every exclusive target `P`, require **EXCLUSIVE `-x`** on `<sha256(P)>.lock` and **SHARED (intention) `-s`** on `<sha256(A)>.lock` for every strict non-root ancestor `A` of `P` (upgrading overlaps to `-x`).
    - Sort all unique canonical lock paths lexicographically (`LC_ALL=C sort -u`) on stable, never-unlinked regular files (rejecting symlinks). Each `flock` takes the next command directly after the lock file. For example, the innermost invocation is `flock -n -o -E 5 -x "$file" sh "$0" --internal-locked ...`. On contention, `flock` unwinds and exits `5` atomically.
    - Because `-o` (`--close`) closes the lock FD before `exec`ing the inner command, **zero lock FDs leak into probe, verification, or private `$WORKDIR` staging children** (`nvim`, `git`, `sha256sum`, temp copies). `SIGKILL` on the inner shell causes the outer `flock` parents to exit immediately and release Layer 1 locks atomically; private `$WORKDIR` staging never touches live `D` or target-side `W`.
  - **Layer 2 — Target-side live-mutation guard (`flock -n -F -E 5` on `.mut.lock`)**:
    - Immediately after acquiring Layer 1, probe every strict ancestor (`-s`) and exclusive target (`-x`) on `<sha256(path)>.mut.lock` via a non-blocking `flock -n -o -E 5 ... true` check; if an orphaned live-mutation child from a `SIGKILL`ed prior run is still writing to target-side `W` or live `D`, fail fast with exit `5`.
    - Wrap **every target-side mutation child** operating on destination `D` or its target-side swap container `W` (`mkdir "$W"`, copying `W/new` or `W/restore` into target-side `W`, `mv`, `ln`, `rm`, `rmdir`) in a sorted `flock -n -F -E 5` chain (`-s` on strict ancestors' `.mut.lock`, `-x` on `D`'s `.mut.lock`, retaining this same leaf and ancestor lock set for its parent operations). Because `-F` (`--no-fork`) execs the mutation command directly with the `.mut.lock` FDs open, the kernel holds the mutation guard until that exact child completes even if the parent shell receives `SIGKILL` mid-operation.
    - **Shared parents**. Do not upgrade a shared ancestor to an exclusive destination just to create it. Concurrent sibling installs rely on atomic `mkdir` and the [receipt rule](#23-createdparentrecord-parentstsv-rows). To exclude pruning while an install depends on a parent, hold a shared `<sha256(parent)>.parent.lock` for each strict ancestor throughout install via the outer `flock -o` chain. Wait for a short pruning operation if necessary. A restore only tries the corresponding exclusive parent lock during empty-directory pruning, under the mutation guard. Skip a busy parent, recheck receipt and emptiness under the lock, and leave any new contents intact. Only conflicting managed destinations trigger the preflight busy result.
- **Confirmed-acquisition same-filesystem swap containers, `prior_kind`-aware branches & ordered teardown (`swap.tsv`)**:
  - **Acquisition**: Generate unique path `W = "<parent(D)>/.azalea-swap-<id>-<order>-<nonce>"`, verify `[ ! -e "$W" ] && [ ! -L "$W" ]`, append `(order, target_path, W, op, nonce, phase=reserving)` to `swap.tsv`, then run atomic `mkdir -m 0700 "$W"` under Layer 2. On `EEXIST` or error, append `phase=aborted` to `swap.tsv` (non-destructive journal record; `manifest.tsv`/`archive/`/`checksums.sha256` stay intact) and exit `4` without touching `W`. Only after `mkdir` succeeds: write `W/.azalea-slot` (`backup_id`, `order`, percent-encoded `target_path`, `op`, `nonce`) and append `phase=acquired` to `swap.tsv`.
  - **Execution branches**:
    - `op == "install"`: populate & verify target-side `W/new` (`phase=staging`), then (`phase=swapping`) move `D -> W/old` (if `D` exists) and `W/new -> D` (attempt `W/old -> D` on a failed second rename only if `D` remains absent), then `phase=cleanup`.
    - `op == "restore"`, **`prior_kind == "absent"` (removal-only branch)**: skip `W/restore`; in `phase=swapping`, move verified published `D -> W/old` (if `D` exists; re-verifying `W/old` matches `published.tsv` after moving so a mid-restore external write cannot be silently deleted), leaving `D` absent, and advance directly to `phase=cleanup` (never running `mv W/restore D`).
    - `op == "restore"`, **`prior_kind` in `{"dir", "file"}` (archive replacement branch)**: populate & verify target-side `W/restore` from verified `archive/<archive_relpath>` (+ compatible additions ONLY when `role == "config"` and `prior_kind == "dir"`) in `phase=staging`, then in `phase=swapping` move `D -> W/old` (if `D` exists; re-verifying `W/old` parity against `W/restore` before cleanup) and `W/restore -> D` (attempt `W/old -> D` on a failed second rename only if `D` remains absent), then `phase=cleanup`.
    - `op == "restore"`, **`prior_kind == "symlink"` (symlink replacement branch)**: recreate `W/restore` directly via `ln -s -- "$decoded_prior_link_target" "$W/restore"` from `manifest.tsv`'s decoded `prior_link_target` (no `archive/` payload exists) and verify raw `readlink "$W/restore"` (sentinel-preserved) matches byte-for-byte (handling relative, trailing-newline, and dangling targets), then in `phase=swapping` move `D -> W/old` (if `D` exists) and `W/restore -> D` (attempt `W/old -> D` on a failed second rename only if `D` remains absent), then `phase=cleanup`.
  - **Validation before cleanup**: After moving `D -> W/old`, revalidate the old entry before replacement or removal, including regular files and symlinks. For install compare it to the archived prior state, and for restore to the published state plus permitted additions. Confirm the replacement at `D` against the opposite inventory (or required absence). On a discrepancy preserve both versions and exit `4`. For an interrupted install that already published `D`, finish its validated teardown before reserving a separate restore swap.
  - **Ordered teardown**: Record `phase=cleanup` in `swap.tsv` after confirming replacement or a safe rollback. Remove verified payload children first. Keep the identity marker unchanged until all payloads are gone. Then run `rm -f "$W/.azalea-slot"`, `rmdir "$W"`, and mark `phase=done`.
- **Authoritative Closed Recovery State-Transition Table (`--restore <id>`)**:

  First preflight every destination without advancing any journal. For each destination inspect only its exact journaled `W` paths, including when `D` appears restored. Reject symlink containers or markers. Any `W` containing children outside `{.azalea-slot, new, old, restore}` or a mismatched `W/.azalea-slot` MUST be preserved untouched with exit `4`.

  | `op` | Last `swap.tsv` `phase` | On-disk `W` & `W/.azalea-slot` | Live `D` & `W` children | Deterministic recovery action |
  | --- | --- | --- | --- | --- |
  | Any | `reserving`, `aborted`, `cleanup`, `done` | `W` absent | Any | Finish `cleanup` as `done`, close an unused `reserving` as `aborted`, and leave terminal phases unchanged. Classify `D` by the rule below. |
  | Any | Any phase (incl. `cleanup` after marker unlink before `rmdir`) | `W` present, **markerless** (empty or non-empty) | Any | **NEVER delete** (protects against inode recycling). Preserve `W` untouched, exit `4`, and print exact `<backup-id>`, `<W>`, and manual inspection/`rmdir` remediation steps. |
  | `install` | `reserving`, `acquired`, `staging` | `W` present, **valid matching marker** | `D` matches `manifest.tsv` (never moved); optional partial/complete `W/new` | Verify `D` against `manifest.tsv`, then discard owned `W/new` via `phase=cleanup -> done`. (Closes crash between writing `W/.azalea-slot` and appending `acquired`.) |
  | `install` | `swapping` | `W` present, **valid matching marker** | Pre-first-rename: `W/old` absent, `D` matches `manifest.tsv` (incl. `absent`), `W/new` present | Verify `D` against `manifest.tsv`, discard owned `W/new` via `phase=cleanup -> done`. |
  | `install` | `swapping` | `W` present, **valid matching marker** | Between-renames: `D` absent, `W/old` present | Validate `W/old` against `manifest.tsv` (digest/mode or sentinel `readlink`), move `W/old -> D` (or recreate `D` from `archive/`/`prior_link_target`), then discard `W/new` via `phase=cleanup -> done`. |
  | `install` | `swapping` | `W` present, **valid matching marker** | Post-second-rename: `D` matches `published.tsv` plus permitted additions, `W/new` absent | Validate `D` and `W/old` (prior state, absent only for an originally absent entry), finish install `cleanup -> done`, then restore `D` separately. |
  | `restore` | `reserving`, `acquired`, `staging` | `W` present, **valid matching marker** | `D` intact matching `published.tsv` (+ permitted `role=config` additions) | Discard incomplete `W/restore`, rebuild & verify `W/restore` (when `prior_kind ~= "absent"`), and continue `swapping -> cleanup -> done`. |
  | `restore` | `swapping` | `W` present, **valid matching marker** | `prior_kind == "absent"`, `D` absent, `W/old` present | Validate `W/old` against `published.tsv`, then proceed directly to `phase=cleanup -> done`. |
  | `restore` | `swapping` | `W` present, **valid matching marker** | Pre-first-rename: `D` matches `published.tsv` (+ permitted `role=config` additions), `W/old` absent | Rebuild/verify `W/restore` (when `prior_kind ~= "absent"`) and execute swap -> `cleanup -> done`. |
  | `restore` | `swapping` | `W` present, **valid matching marker** | Between-renames (`prior_kind ~= "absent"`): `D` absent, `W/old` & `W/restore` present | Validate `W/old` against `published.tsv` (+ permitted `role=config` additions) and validate `W/restore` against `manifest.tsv` (unified per-entry merge validator for `role=config` `prior_kind=dir` including `W/old`-to-`W/restore` compatible-addition parity; exact digest/mode for `file`/plugin `dir`; raw `readlink` for `symlink`), complete `mv "$W/restore" "$D"` -> `phase=cleanup -> done`. |
  | `restore` | `swapping` | `W` present, **valid matching marker** | Post-second-rename (`prior_kind ~= "absent"`): `D` present, `W/restore` absent | Validate restored `D` against `manifest.tsv` (same unified validator + `W/old`-to-`D` parity when `W/old` present) and validate `W/old` against `published.tsv`, then proceed directly to `phase=cleanup -> done`. |
  | Any | `cleanup` | `W` present, **valid matching marker** | Only validated remnants | Recheck `D` and the surviving subset of the validated old tree against the corresponding inventory, including parity for surviving additions. Reject changed or unexpected content. Resume ordered teardown, retaining the marker until last. |
  | Any | Any state not matching above | Any | Mismatched `D`/`W/old`/`W/restore` or unknown `W` child | Abort immediately with exit `4`, preserving `D`, `W`, and backup records intact for operator remediation. |

  For `ready` and `restoring`, once no live swap requires recovery, a destination with no install reservation must match its prior state. For a journaled destination, skip an exact prior state or a validated restored config merge, including after rollback or a crash before the first rename. Otherwise require the full published inventory plus permitted additions before scheduling restore. If neither state matches, stop with exit `4`. Simulate these decisions for every destination during preflight and recheck them during execution.

- **Lifecycle state machine**:
  - `Check`: `ValidateTMPDIR -> CreateAndValidateWorkdir -> PhaseAProbe (write-free: NVIM_LOG_FILE=/dev/null + disjoint temp XDG; checks nvim >= 0.12.0, git >= 2.17, flock, disk/inodes, manifest/lock) -> PhaseBToolBindingCheck (read-only host-level root=nil via toolchains.resolve for fzf [incl. >= 0.36.0], rg, fd against --source local.lua when --symlink is passed, else installed Azalea copy local.lua or defaults) -> Report` (acquires no locks, writes zero live files by Azalea).
  - `Install`: `ValidateTMPDIR -> CreateAndValidateWorkdir -> PhaseAProbe (write-free, profile-independent; reads manifest leaf names) -> AcquireLayer1Locks (flock -n -o -E 5 hierarchical -s ancestors / -x targets) -> ProbeLayer2MutLocks -> LiveOverlapCheck -> SnapshotModeProfile (under lock: installed Azalea copy local.lua for copy mode excluding --source; --source local.lua for --symlink mode) -> PhaseBToolBindingValidation (host-level root=nil toolchains.resolve incl. fzf >= 0.36.0; zero lock FDs inherited) -> PrivateWorkdirStage (zero lock FDs inherited) -> VerifyPass1Clean -> VerifyPass2ExactTargetProfile -> RecheckModeSnapshot -> BackupCreate (creating -> manifest/parents/published/checksums -> compare archived copy profile with verified snapshot -> ready) -> RecheckBeforePublication -> CreateParentsWithReceipts -> PublishSwap (Layer 2 flock -F per-mutation guard on target-side W and D -> ordered phase=cleanup teardown) -> ReleaseLocks`.
  - `Restore` (independent of current `nvim`, `git`, `plugin_manifest.lua`, and `lazy-lock.json` so disaster recovery succeeds even if Neovim or the source checkout is broken): `ParseBackupPathsReadOnly (pure POSIX sh/awk read of manifest.tsv & parents.tsv with ZERO temp files or Neovim launch) -> ValidateMinimalRecoveryTools (sh, awk, flock, sha256sum, readlink, GNU coreutils and find — NO nvim/git/lockfile required) -> ValidateTMPDIR (against ALL backup-recorded destinations + current env) -> CreateAndValidateWorkdir -> AcquireLayer1Locks (flock -n -o -E 5 hierarchical -s ancestors / -x backup dir + all backup-recorded leaves + plugin parent) -> ProbeLayer2MutLocks -> RevalidateBackupUnderLock (re-read & verify status in {ready, restoring}, targets, payload kinds & checksums.sha256) -> LiveOverlapCheck -> PreflightAllDestinations (full working-tree + mode + protected .git inventory & op-aware swap.tsv validation across EVERY target before first mutation; apply the classification above to ready and restoring backups) -> MarkRestoring -> ReverseRestoreSwap (Layer 2 flock -F per-mutation guard -> closed recovery table above -> re-verify W/old after D -> W/old before cleanup -> ordered teardown) -> PruneEmptyCreatedParents (parents.tsv plus matching receipts) -> MarkRestored -> ReleaseLocks`.
- **Concurrency model & failure invariants**:
  - Advisory `flock` coordinates concurrent Azalea installer/restore processes; external non-Azalea processes (e.g., an open editor or manual `git`) do not honor Azalea locks.
  - **Preflight rejection invariant**. A failure before `BackupCreate` or `MarkRestoring` leaves live destinations and backup records untouched. A failure during backup creation leaves any incomplete backup in `creating` and never publishes. A conflict detected after `ready` keeps the backup and reports its ID.
  - **Mid-swap / mid-restore failure invariant (after journaling begins)**: Any error, `mkdir` acquisition failure (`phase=aborted`), unexpected external write detected after `D -> W/old`, or crash across any boundary preserves user data (never deleting unverified `W/old` or markerless `W`) and keeps `manifest.tsv`, `archive/`, `checksums.sha256`, and `swap.tsv` intact for recovery/remediation via `--restore <id>`.
  - Interrupted `--restore` (`status == restoring`) is safely retryable after every journal/marker/rename boundary via `--restore <id>`. A markerless or inconsistent swap requires the reported manual inspection first.

---

## 3. Local Override Profile (`LocalOverrideConfig`) & Executable Resolution

Loaded once by `lua/azalea/config.lua` from gitignored `lua/azalea/local.lua` strictly anchored at `(opts and opts.config_root or vim.fn.stdpath("config")) .. "/lua/azalea/local.lua"` (optional; absence checked via `vim.uv.fs_stat()` before `loadfile()`, never scanning unrelated `&runtimepath` entries).

| Field | Type | Default | Validation Unit & Rule |
| --- | --- | --- | --- |
| `colorscheme` | `string \| nil` | `nil` (resolves to `"catppuccin-mocha"` on confirmed RGB) | Scalar; non-empty string or `nil`; `nil` or `^catppuccin` keeps `catppuccin/nvim` enabled (`lazy = true`) |
| `icon_style` | `"ascii" \| "glyph"` | `"ascii"` | Scalar enum; invalid values fall back to `"ascii"` with warning |
| `autoformat` | `boolean` | `false` | Scalar boolean only |
| `largefile` | `table` | `{ max_bytes = 1048576, max_lines = 25000 }` | Container type validated as unit before fields; `max_bytes` & `max_lines` validated per field as positive integers |
| `features` | `table<string, boolean>` | All `false` (17 keys per [docs/PRD.md](../../docs/PRD.md#local-configuration)) | Container validated as unit before fields; boolean per known key (`osc52_bidirectional` active in v0.1, others stored & inert) |
| `tools` | `table<string, boolean>` | All `false` (`octo`, `leetcode`, `lazygit`) | Container validated as unit before fields; boolean per known key |
| `toolchains` | `table<string, string>` | `{}` | Container validated as unit before entries; non-empty string path per tool key; never mutates `vim.env.PATH` |
| `projects` | `table<string, ProjectOverride>` | `{}` | Container validated as unit; keys expanded (`vim.fn.expand`) and canonicalized (`vim.uv.fs_realpath` with `vim.fs.normalize` fallback); plain CLI bindings live in `projects[root].toolchains` (`table<string, string>`, validated like top-level `toolchains`), while structured bindings such as `cpp_lsp = { server, cmd, args? }` are validated atomically as one record |

### 3.1 `ExecutableResolutionResult` (`lua/azalea/core/toolchains.lua`)

| Field | Type | Description |
| --- | --- | --- |
| `name` | `string` | Logical tool identifier (e.g., `"fzf"`, `"rg"`, `"fd"`, `"git"`) |
| `status` | `"ok" \| "broken" \| "missing"` | `"ok"` when resolved & executable; `"broken"` when an explicit `projects` or `toolchains` binding is non-executable (halts fallback); `"missing"` when absent from all tiers |
| `source` | `"project" \| "toolchains" \| "managed" \| "host_path" \| "none"` | Winning or failing resolution tier |
| `path` | `string \| nil` | Resolved executable path (or broken explicit path) |
| `managed_tier` | `"not_provisioned_in_v0.1" \| "verified"` | Always `"not_provisioned_in_v0.1"` in v0.1, including early returns. `"verified"` is reserved for a later release. |
| `error` | `string \| nil` | Actionable diagnostic when `status ~= "ok"` |

---

## 4. Base UI Host Bridge & Devon Models

### 4.1 Devon Models

Devon owns `DevonRowSpec`, `DevonTreeNode`, and `DevonStatusItem`. Clients pass stable backend IDs in rows and nodes. Devon uses display width for layout and exact UTF-8 byte ranges from the final rendered line for highlights and cell updates. Devon manages buffer ownership, row indexes, and status state. [Toolkit types](../../docs/UI_TOOLKIT_DESIGN.md#51-核心共享类型约定)

### 4.2 `AzaleaUiThemeConfig` (`lua/azalea/ui/theme.lua`)

| Field | Type | Description |
| --- | --- | --- |
| `border` | `string` | `"rounded"` for visible Devon floats. Devon uses explicit `"none"` for structural floats and tiny-screen fit fallback. |
| `help_key` | `string` | `"g?"` in Devon console buffers, preserving `?` for native reverse search. |
| `icons` | `table` | `{ preset = "ascii" }` by default or `{ preset = "nerd" }` for `icon_style = "glyph"`. Valid override slots are `expanded`, `collapsed`, `leaf`, `indent_guide`, `mark`, `truncate`, `separator`, `hint_sep`, `prompt`, `ok`, `warn`, `error`, `info`, `loading`. |
| `highlights` | `table` | `Devon*` semantic highlight links for `catppuccin-mocha` with a readable native `default` fallback. |

### 4.3 `HostUiBridgeState` (`lua/azalea/ui/init.lua`)

| Field | Type | Description |
| --- | --- | --- |
| `initialized` | `boolean` | Starts `false` and guards host initialization so only one successful setup configures Devon. |
| `register_ui_input` | `boolean` | Defaults to `true` and enables Core `mini.input` for global `vim.ui.input`. |
| `register_ui_select` | `boolean` | Defaults to `true` and enables Core `fzf-lua` for global `vim.ui.select` with `{ no_hide = true }`. |

The bridge checks Devon’s API level and capabilities, then passes the host theme and `on_status_change` callback to `devon.setup()`. The callback requests a `mini.statusline` redraw. [Host bridge contract](contracts/base-ui-api.md)

---

## 5. Status Progress Entry (`DevonStatusItem`)

Devon owns each `DevonStatusItem` snapshot. Azalea delegates storage, ordering and expiry to Devon. `clear_after_ms` is a nonnegative notification option, separate from the returned snapshot. The host reads the shared MRU slot through `ui.status(opts?)` and sends updates through `ui.notify(...)`. [Toolkit status contract](../../docs/UI_TOOLKIT_DESIGN.md#56-并发进度槽通知委托与安全复制)

| Field | Type | Constraints | Description |
| --- | --- | --- | --- |
| `key` | `string` | Required nonempty key for progress, namespaced as `"<client>:<op>"` for clients | Updates replace the entry for that key. Notifications without a key go to the one-shot sink. |
| `text` | `string` | Devon sanitizes `\r` and `\n` and truncates to a display-width budget when rendering. | The statusline requests literal `%` escaping via `escape_statusline = true`. |
| `level` | `integer` | A resolved `vim.log.levels.*` severity | Completed warnings and errors also reach the one-shot notification sink. |
| `done` | `boolean` | `false` for running entries, `true` for completed ones | Terminal entries clear after `clear_after_ms`, defaulting to 3,000 ms. |
| `updated_at` | `integer` | Monotonic timestamp in milliseconds | Devon displays the most recently updated active entry with a `(+N)` count when other entries are active. Publication order breaks ties. |
| `status` | `string` or `nil` | Optional `running`, `success`, `failed` or `cancel` | The last three mark the entry done. |
| `percent` | `integer` or `nil` | Optional, 0 to 100 inclusive | Omit for unknown progress. 100 alone leaves the entry running. |
| `title` | `string` or `nil` | Optional | Operation title. |
| `source` | `string` or `nil` | Optional | Publisher metadata. The key still identifies the entry. |
