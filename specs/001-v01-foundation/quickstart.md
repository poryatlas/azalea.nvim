# Quickstart Validation Guide: Azalea v0.1 Foundation

**Feature**: [spec.md](spec.md) | **Plan**: [plan.md](plan.md) | **Contracts**: [installer-cli.md](contracts/installer-cli.md) · [base-ui-api.md](contracts/base-ui-api.md) · [local-config-schema.md](contracts/local-config-schema.md) · [health-and-core.md](contracts/health-and-core.md)

Use this procedure to verify the [v0.1 implementation](plan.md#delivery-slices--ci-sequencing). Run the blocks in order in a fresh POSIX shell from the repository root. Record each endpoint and any unavailable checks.

## 1. Prerequisites & Explicit Endpoint Variables

Use absolute paths to Neovim 0.12.0 (minimum), 0.12.6 (reference) and 0.13.0 (compatibility). On older glibc hosts, select compatible source builds if the executable probes fail. Install Git 2.17+, util-linux `flock` and `unshare`, GNU coreutils and tar, `find`, `awk`, `rg`, `fd`, `fzf >= 0.36.0`, StyLua 2.1.0, Python 3, tmux and the Spec Kit CLI. If needed, place an executable `fd` shim for `fdfind` on the test PATH before isolation. Child socket tracing uses optional `strace`.

Set `AZALEA_PLUGIN_CACHE` to an existing absolute path outside the checkout containing read-only bare mirrors named `<name>.git`. Use the [nine D1 entries](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson), including the peeled commit of `devon.nvim` `v0.2.1` in [the lockfile](../../lazy-lock.json). **Optional online preparation** is a separate operation before this procedure. For each D1 repository run `git clone --mirror "https://github.com/$repo.git" "$AZALEA_PLUGIN_CACHE/$name.git"` with its exact repository and lock key, or supply an equivalent offline bundle unpacked as bare mirrors. The checks below must fail on missing pins without fetching them.

```sh
set -eu
NVIM_0120="${NVIM_0120:-$HOME/.cache/azalea-dev/nvim-0.12.0/bin/nvim}"
NVIM_0126="${NVIM_0126:-$HOME/.cache/azalea-dev/nvim-0.12.6/bin/nvim}"
NVIM_0130="${NVIM_0130:-$HOME/.cache/azalea-dev/nvim-0.13.0/bin/nvim}"
: "${AZALEA_PLUGIN_CACHE:?Set the absolute directory of the nine verified mirrors}"
export AZALEA_PLUGIN_CACHE
for path in "$NVIM_0120" "$NVIM_0126" "$NVIM_0130" "$AZALEA_PLUGIN_CACHE"; do
  case "$path" in /*) ;; *) echo "Expected absolute path: $path" >&2; exit 1 ;; esac
done
unshare -rn true || { echo "Network isolation unavailable" >&2; exit 1; }
check_version() {
  version_output=$(unshare -rn -- "$1" --version)
  [ "$(printf '%s\n' "$version_output" | sed -n '1p')" = "NVIM v$2" ] ||
    { echo "Expected Neovim $2 at $1" >&2; exit 1; }
}
check_version "$NVIM_0120" 0.12.0
check_version "$NVIM_0126" 0.12.6
check_version "$NVIM_0130" 0.13.0
unshare -rn -- python3 tests/mirrors.py
unshare -rn -- python3 - <<'PY'
import json
from pathlib import Path

pins = json.loads(Path("lazy-lock.json").read_text(encoding="utf-8"))
if pins["devon.nvim"]["commit"] != "4cf867648d1e94c5e165c9962f5eead3babe3e5f":
    raise SystemExit("Check the Devon v0.2.1 pin against D1")
PY
```

## 2. Static & Guardrail Checks

Check shell files individually. A single `sh -n` invocation parses only its first file operand.

```sh
stylua --check .
for script in install.sh tests/*.sh \
  .githooks/pre-commit .githooks/commit-msg .githooks/pre-push; do
  sh -n "$script"
done
.githooks/pre-commit --check-tracked-paths
.githooks/pre-commit --check-tracked-secrets
git diff --check
specify integration status
```

Require zero failures and an `OK` integration status with zero managed-file collisions. Check tracked Markdown and working-tree specs for UTF-8, LF, one final newline, relative links and anchors. Compare the English and Simplified Chinese versions of the README, PRD, roadmap, contributing guide and release notes.

## 3. Installer Readiness, Staged Copy/Symlink & Restore Validation

Take a snapshot of tracked working files including unstaged edits. Include any new test files in the index before taking the snapshot. Run both modes only against that snapshot, so symlink mode cannot load an ignored private profile. Create fresh disposable paths for each case and keep `TMPDIR` separate from source, backups and destinations. The shell removes only its temporary tree on exit.

```sh
tmp_root=$(mktemp -d /tmp/azalea-v01-check.XXXXXXXX)
trap 'rm -rf -- "$tmp_root"' EXIT
source_dir="$tmp_root/source"
mkdir "$source_dir" "$tmp_root/tmp"
git ls-files -z >"$tmp_root/tracked"
tar --null --no-recursion -T "$tmp_root/tracked" -cf "$tmp_root/source.tar"
tar -C "$source_dir" -xf "$tmp_root/source.tar"
[ ! -e "$source_dir/lua/azalea/local.lua" ] && [ ! -L "$source_dir/lua/azalea/local.lua" ] || exit 1
unset AZALEA_BACKUP_ROOT NVIM NVIM_LOG_FILE VIMINIT EXINIT VIM VIMRUNTIME
export TMPDIR="$tmp_root/tmp"
fresh_case() {
  case_dir=$(mktemp -d "$tmp_root/case.XXXXXXXX")
  export HOME="$case_dir/home" XDG_RUNTIME_DIR="$case_dir/run"
  mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR"
  export XDG_CONFIG_HOME="$case_dir/config" XDG_DATA_HOME="$case_dir/data"
  export XDG_STATE_HOME="$case_dir/state" XDG_CACHE_HOME="$case_dir/cache"
  export XDG_CONFIG_DIRS="$case_dir/config-dirs" XDG_DATA_DIRS="$case_dir/data-dirs"
  export NVIM_APPNAME=azalea-test
}
installer() {
  unshare -rn -- sh "$source_dir/install.sh" "$@"
}
for bin in "$NVIM_0120" "$NVIM_0126" "$NVIM_0130"; do
  for kind in copy symlink; do
    fresh_case
    set --
    [ "$kind" != symlink ] || set -- --symlink
    installer --check --nvim "$bin" "$@"
    for d in "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"; do
      [ ! -e "$d" ] && [ ! -L "$d" ] || { echo "Unexpected path: $d" >&2; exit 1; }
    done
    installer --install --nvim "$bin" "$@" >"$case_dir/install.out"
    cat "$case_dir/install.out"
    config="$XDG_CONFIG_HOME/$NVIM_APPNAME"
    if [ "$kind" = symlink ]; then
      [ "$(readlink "$config")" = "$source_dir" ]
    else
      [ -d "$config" ] && [ ! -L "$config" ] || exit 1
    fi
    cmp lazy-lock.json "$config/lazy-lock.json"
    # A fresh install has exactly one backup.
    set -- "$XDG_STATE_HOME"/azalea-backups/*/manifest.tsv
    [ "$#" -eq 1 ] && [ -f "$1" ] || exit 1
    backup=${1%/manifest.tsv}
    grep -F -- "${backup##*/}" "$case_dir/install.out" >/dev/null
    installer --restore "${backup##*/}"
    [ ! -e "$config" ] && [ ! -L "$config" ] || exit 1
    cmp lazy-lock.json "$source_dir/lazy-lock.json"
  done
done
```

Require write-free checks of live roots, two staging passes (all nine locked SHAs and loadability with defaults, then the exact replacement profile), backups before publication and restoration of each original entry. See the [installer contract](contracts/installer-cli.md) for mode-specific profile selection and exit codes. Section 5 covers populated roots and interrupted operations.

<a name="4-network-isolated-post-vimenter-startup-oil--health-smoke-both-endpoints"></a>

## 4. Network-Isolated Post-`VimEnter` Startup, Oil & Health Smoke

Use the same launch checks for startup, first opening a directory and health. The pre-init observer records Lua IP operations, including resolution, while allowing idle handles and local subprocesses. After `VimEnter`, drain scheduled callbacks, verify provisioning and check the selected mode. Each launch needs a clean exit, a fresh success marker and empty stderr.

When available, `strace -f -s 0` traces connection and send calls in the editor and children, suppressing payload strings. Check decoded destination address families only. Report unavailable tracing separately even when isolation and the Lua assertions pass.

```sh
for bin in "$NVIM_0120" "$NVIM_0126" "$NVIM_0130"; do
  fresh_case
  NVIM_BIN="$bin" sh "$source_dir/tests/smoke.sh" startup oil health
done
```

The [smoke runner](../../tests/smoke.sh) enters a network namespace and installs a fresh copy for each mode. Its [post-startup checks](../../tests/smoke_post.lua) must read the completed report even when Neovim 0.13.0 runs `:checkhealth azalea` asynchronously. Measure the entire command through report completion within 5,000 ms. Fail on timeout, any health error or a missing Base UI result.

<a name="5-automated-contract-suite-standalone-client-isolation--dual-endpoint-pty--osc-52"></a>

## 5. Automated Contract Suite, Standalone Client Isolation & PTY / OSC 52

Run the full suite against the same verified cache. Each runner enters a network namespace and isolates its individual scenarios with fresh XDG roots and a disposable `NVIM_APPNAME`. Headless editor assertions run after `VimEnter`. Reserve synthetic repositories for fault injection. Set `GIT_217` and `GIT_250` to absolute paths when those versions are available.

```sh
for bin in "$NVIM_0120" "$NVIM_0126" "$NVIM_0130"; do
  fresh_case
  NVIM_BIN="$bin" sh "$source_dir/tests/run.sh"
  for git_bin in "${GIT_217:-}" "${GIT_250:-}"; do
    [ -n "$git_bin" ] || continue
    fresh_case
    NVIM_BIN="$bin" GIT_BIN="$git_bin" sh "$source_dir/tests/install_spec.sh"
  done
  fresh_case
  NVIM_BIN="$bin" python3 "$source_dir/tests/pty_osc52_spec.py"
done
```

Report **Offline headless**, **PTY / OSC 52** and **Live LSP / external frontend** separately per [AGENTS.md](../../AGENTS.md). Record commands, exact versions, pass/fail results and reasons for unavailable checks. Live LSP and external frontends are outside v0.1.

### Offline headless acceptance

- **Startup and health**. Both plain startup and first-launch `nvim .` complete with zero IP attempts and zero stderr bytes. The directory opens in Oil. Health starts zero daemons and reports no errors in a clean install. Verify checks 1–6 independently of the Phase 6 Base UI gate. Exercise a direct child ignoring `SIGTERM` (escalation within 2,000 ms) and a descendant holding pipes open (report within 5,000 ms regardless of descendant reaping). Test project-specific tool bindings from two distinct project buffers, host-only installer resolution, broken overrides, `fzf >= 0.36.0` and unchanged global `PATH`.
- **Installer**. Cover drift of copy and symlink profiles, conflicting and disjoint paths including sibling installs sharing a missing parent, cross-filesystem swaps, temporary-directory overlap, contention including orphaned mutation children, and failure before publication. Restore with only the [minimal recovery tools](contracts/installer-cli.md#3-non-negotiable-invariants), without Git, Neovim or a working source manifest or lockfile. Verify archived content and POSIX modes, symlink targets, compatible additions, preserved personal data and conflicts involving ignored files, modes or protected Git state. Inject interruptions and retry each applicable transition in the [recovery table](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine). Assert documented conflict outcomes, preservation of unowned directories and actionable recovery instructions.
- **Core and navigation**. Verify root selection including linked worktrees, deepest matching workspace and window-local cwd. Check inclusive large-file thresholds, below-limit controls, custom limits, plain-read guards and buffer/window restoration. Check that large and plain reads suppress yank and bracket highlights while `%` still works, and that a normal reload below the thresholds restores highlighting. Verify real `<leader>j` jumps with ASCII and mixed-case multilingual text under `smartcase`. Exercise guarded undo history, session save/load including cleanup failure, one shared terminal across tabs, clean Lua and plain-text symbol fallback, selective replacement and key ownership. Use separate launches for truecolor, low-color, malformed profiles and missing checkouts.
- **Base UI**. Run the same console fixture in a clean `-u NONE -i NONE --noplugin` process with only locked Devon and the fixture, Azalea absent from `runtimepath`, then inside Azalea with shared styling and progress. Record median and p95 refresh times for the 500-row, two-column table on each endpoint. Verify API level 1 or higher and the nine required features, ASCII and Nerd Font presets, stable IDs on refresh and reorder, multilingual byte ranges, bounded logs, keyboard help, selection success and cancellation, and concurrent progress with literal percent signs. Exercise rapid filter input, submit, Escape, Ctrl-C, owner close and immediate `handle:cancel()` with exactly one completion and restored focus. Check Cancel-default confirmation and bound-record loss. Logs keep streaming during global input. [Base UI contract](contracts/base-ui-api.md)
- **Adapter diagnostics**. Require five component-specific `OK Base UI:` entries and zero Base UI warnings or errors for default setup. Test each disabled adapter separately in a fresh process with its flag set before first setup. Expect `INFO` for that adapter, no registration, and normal readiness for the other components. Verify idempotent setup and rejection of mixed reports using the [health contract](contracts/health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea).

### PTY / OSC 52 acceptance

On all three versions capture direct PTY and tmux bytes for characterwise, linewise and blockwise explicit copies, cached paste preserving text and register type, no clipboard traffic for ordinary `yy`/`p` and zero default read queries. Record terminal and tmux settings. Resize with focus in the detail pane and in the open filter, checking `on_pane_rebind(name, winid)`, retained input and clean teardown.

In the installed Azalea host, open a Devon prompt from a running built-in terminal in Terminal mode (`t`). Send consecutive keystrokes through the PTY and check Insert mode (`i`) and the complete input. Exercise both submit and cancellation. Each must complete exactly once with the full string or `nil`, restore the original terminal window and buffer, and leave it in Terminal-Normal mode (`nt`). Record any real SSH session separately from local PTY and tmux tests.
