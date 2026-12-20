# Quickstart Validation Guide: Azalea v0.1 Foundation

**Feature**: [spec.md](spec.md) | **Plan**: [plan.md](plan.md) | **Contracts**: [installer-cli.md](contracts/installer-cli.md) · [base-ui-api.md](contracts/base-ui-api.md) · [local-config-schema.md](contracts/local-config-schema.md) · [health-and-core.md](contracts/health-and-core.md)

Use this procedure to verify the [v0.1 implementation](plan.md#delivery-slices--ci-sequencing). Run the blocks in order in a fresh POSIX shell from the repository root. Record each endpoint and any unavailable checks.

## 1. Prerequisites & Explicit Endpoint Variables

Use absolute paths to Neovim 0.12.0 and 0.12.6. On older glibc hosts, select compatible source builds if the executable probes fail. Install Git 2.17+, util-linux `flock` and `unshare`, GNU coreutils and tar, `find`, `awk`, `rg`, `fd`, `fzf >= 0.36.0`, StyLua 2.1.0, Python 3, tmux and the Spec Kit CLI. If needed, place an executable `fd` shim for `fdfind` on the test PATH before isolation. Child socket tracing uses optional `strace`.

Set `AZALEA_PLUGIN_CACHE` to an existing absolute path outside the checkout containing read-only bare mirrors named `<name>.git`. Use the [nine D1 entries](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson), including `devon.nvim` at the peeled `v0.1.0` commit. **Optional online preparation** is a separate operation before this procedure. For each D1 repository run `git clone --mirror "https://github.com/$repo.git" "$AZALEA_PLUGIN_CACHE/$name.git"` with its exact repository and lock key, or supply an equivalent offline bundle unpacked as bare mirrors. The checks below must fail on missing pins without fetching them.

```sh
set -eu
NVIM_0120="${NVIM_0120:-$HOME/.cache/azalea-dev/nvim-0.12.0/bin/nvim}"
NVIM_0126="${NVIM_0126:-$HOME/.cache/azalea-dev/nvim-0.12.6/bin/nvim}"
: "${AZALEA_PLUGIN_CACHE:?Set the absolute directory of the nine verified mirrors}"
export AZALEA_PLUGIN_CACHE
for path in "$NVIM_0120" "$NVIM_0126" "$AZALEA_PLUGIN_CACHE"; do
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
unshare -rn -- python3 - <<'PY'
import json, os, re, subprocess
from pathlib import Path

cache = Path(os.environ["AZALEA_PLUGIN_CACHE"])
pins = json.loads(Path("lazy-lock.json").read_text(encoding="utf-8"))
if len(pins) != 9 or pins["devon.nvim"]["commit"] != "edddb3b8d8ca78729a8a92ef063f3004d76e8c21":
    raise SystemExit("Check the v0.1 lock against D1")
for name, pin in pins.items():
    sha = pin["commit"]
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise SystemExit(f"Invalid pin for {name}")
    repo = cache / (name + ".git")
    got = subprocess.check_output(
        ["git", "--git-dir", str(repo), "rev-parse", "--verify", sha + "^{commit}"], text=True
    ).strip()
    if got != sha:
        raise SystemExit(f"Invalid mirror commit for {name}")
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

Require zero failures and an `OK` integration status with zero managed-file collisions. Check tracked Markdown and working-tree specs for UTF-8, LF, one final newline, relative links and anchors. Compare all four English and Simplified Chinese pairs.

## 3. Installer Readiness, Staged Copy/Symlink & Restore Validation

Take a snapshot of tracked working files including unstaged edits. Run both modes only against that snapshot, so symlink mode cannot load an ignored private profile. Create fresh disposable paths for each case and keep `TMPDIR` separate from source, backups and destinations. The shell removes only its temporary tree on exit.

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
  export NVIM_APPNAME=azalea-test
}
installer() {
  unshare -rn -- sh "$source_dir/install.sh" "$@"
}
for bin in "$NVIM_0120" "$NVIM_0126"; do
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

## 4. Network-Isolated Post-`VimEnter` Startup, Oil & Health Smoke (Both Endpoints)

Use the same launch checks for startup, first opening a directory and health. The pre-init observer records Lua IP operations, including resolution, while allowing idle handles and local subprocesses. After `VimEnter`, drain scheduled callbacks, verify provisioning and check the selected mode. Each launch needs a clean exit, a fresh success marker and empty stderr.

When available, `strace -f -s 0` traces connection and send calls in the editor and children, suppressing payload strings. Check decoded destination address families only. Report unavailable tracing separately even when isolation and the Lua assertions pass.

```sh
cat >"$tmp_root/smoke_pre.lua" <<'LUA'
-- Loaded via --cmd strictly BEFORE init.lua executes: observe actual IP connect/send/resolve ops.
_G.__azalea_smoke_pre_ran = true
_G.__azalea_net_attempts = {}

local function record_ip(op)
  table.insert(_G.__azalea_net_attempts, op)
end

local function wrap_fn(tbl, key, label)
  if type(tbl) == "table" and type(tbl[key]) == "function" then
    local orig = tbl[key]
    tbl[key] = function(...)
      record_ip(label)
      return orig(...)
    end
  end
end

-- Wrap functional libuv entry points (idle handle allocation/close is NOT flagged)
wrap_fn(vim.uv, "tcp_connect", "tcp_connect")
wrap_fn(vim.uv, "udp_connect", "udp_connect")
wrap_fn(vim.uv, "udp_send", "udp_send")
wrap_fn(vim.uv, "udp_try_send", "udp_try_send")
wrap_fn(vim.uv, "getaddrinfo", "getaddrinfo")
wrap_fn(vim.uv, "getnameinfo", "getnameinfo")

-- Wrap userdata method calls (tcp:connect, udp:connect/send/try_send)
local probe_tcp = vim.uv.new_tcp()
if probe_tcp then
  local mt = getmetatable(probe_tcp)
  probe_tcp:close()
  if type(mt) == "table" and type(mt.__index) == "table" then
    wrap_fn(mt.__index, "connect", "tcp:connect")
  end
end
local probe_udp = vim.uv.new_udp()
if probe_udp then
  local mt = getmetatable(probe_udp)
  probe_udp:close()
  if type(mt) == "table" and type(mt.__index) == "table" then
    wrap_fn(mt.__index, "connect", "udp:connect")
    wrap_fn(mt.__index, "send", "udp:send")
    wrap_fn(mt.__index, "try_send", "udp:try_send")
  end
end
LUA

cat >"$tmp_root/smoke_post.lua" <<'LUA'
-- Loaded via -c strictly AFTER init.lua registers its VimEnter hooks, BEFORE VimEnter fires.
local marker = assert(vim.env.AZALEA_SMOKE_MARKER)
local mode = vim.env.AZALEA_SMOKE_MODE or "startup"

local function escape_lua_pattern(s)
  return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local function assert_base_ui_health_ok(lines, component, extra_tokens)
  local comp_pat = "^%s*%-[^%w]*OK%s+Base UI:%s+" .. escape_lua_pattern(component) .. "(.*)$"
  for _, line in ipairs(lines) do
    local rest = line:match(comp_pat)
    if rest and (rest == "" or not rest:match("^[%w_%-%.]")) then
      local matched = true
      for _, tok in ipairs(extra_tokens or {}) do
        if not rest:find(tok, 1, true) then
          matched = false
          break
        end
      end
      if matched then
        return
      end
    end
  end
  error("missing OK Base UI health line for " .. component .. ":\n" .. table.concat(lines, "\n"))
end

local function assert_no_base_ui_warnings(lines)
  for _, line in ipairs(lines) do
    if line:match("^%s*%-[^%w]*WARNING%s+Base UI:") or line:match("^%s*%-[^%w]*ERROR%s+Base UI:") then
      error("unexpected Base UI health warning/error:\n" .. line)
    end
  end
end

local function run_assertions()
  local ok, err = xpcall(function()
    assert(_G.__azalea_smoke_pre_ran == true, "smoke_pre.lua did not run before init.lua")
    assert(vim.g.azalea_provisioned == true, "Azalea init.lua did not load provisioned baseline")
    assert(vim.v.vim_did_enter == 1, "VimEnter did not complete")
    assert(vim.v.errmsg == "", "startup errmsg: " .. tostring(vim.v.errmsg))
    assert(mode == "startup" or mode == "oil" or mode == "health")
    if mode == "oil" then
      assert(vim.bo.filetype == "oil", "expected oil filetype, got: " .. tostring(vim.bo.filetype))
    elseif mode == "health" then
      local t0 = vim.uv.hrtime()
      vim.cmd("silent checkhealth azalea")
      local elapsed_ms = (vim.uv.hrtime() - t0) / 1e6
      assert(elapsed_ms <= 5000, "checkhealth exceeded 5000ms: " .. elapsed_ms)
      local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
      local report = table.concat(lines, "\n")
      assert(report:find("azalea", 1, true), "missing azalea health section")
      assert_no_base_ui_warnings(lines)
      assert_base_ui_health_ok(lines, "devon.nvim", { "api_level" })
      assert_base_ui_health_ok(lines, "mini.input")
      assert_base_ui_health_ok(lines, "fzf-lua vim.ui.select")
      assert_base_ui_health_ok(lines, "devon table")
      assert_base_ui_health_ok(lines, "devon status")
      for _, line in ipairs(lines) do
        if line:match("^%s*%-[^%w]*ERROR%s+") then
          error("unexpected health ERROR:\n" .. report)
        end
      end
    end
    local hits = assert(_G.__azalea_net_attempts)
    assert(#hits == 0, "outbound IP operation attempted: " .. table.concat(hits, ", "))
  end, debug.traceback)
  if not ok then
    io.stderr:write(tostring(err) .. "\n")
    vim.cmd("cquit 1")
    return
  end
  local fh = assert(io.open(marker, "w"))
  fh:write("ok\n")
  fh:close()
  vim.cmd("qa!")
end

vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    -- Drain scheduled callbacks queued by init.lua/plugin VimEnter hooks before asserting.
    vim.schedule(function()
      vim.wait(100, function()
        return false
      end, 10)
      vim.schedule(run_assertions)
    end)
  end,
})
LUA

strace_ok=0
if command -v strace >/dev/null 2>&1 \
  && unshare -rn -- strace -f -s 0 -e trace=connect,sendto,sendmsg,sendmmsg -o /dev/null true >/dev/null 2>&1; then
  strace_ok=1
fi

for bin in "$NVIM_0120" "$NVIM_0126"; do
  for mode in startup oil health; do
    fresh_case
    installer --install --nvim "$bin"
    [ ! -e "$XDG_CONFIG_HOME/$NVIM_APPNAME/lua/azalea/local.lua" ]
    marker="$case_dir/ok.marker"
    stderr_log="$case_dir/stderr.log"
    trace_log="$case_dir/strace.log"
    set --
    [ "$mode" != oil ] || set -- .
    set -- "$bin" --headless -i NONE \
      --cmd 'lua dofile(assert(vim.env.AZALEA_SMOKE_PRE))' \
      -c 'lua dofile(assert(vim.env.AZALEA_SMOKE_POST))' "$@"
    if [ "$strace_ok" -eq 1 ]; then
      set -- strace -f -s 0 -e trace=connect,sendto,sendmsg,sendmmsg -o "$trace_log" -- "$@"
    fi
    rc=0
    AZALEA_SMOKE_PRE="$tmp_root/smoke_pre.lua" \
      AZALEA_SMOKE_POST="$tmp_root/smoke_post.lua" \
      AZALEA_SMOKE_MARKER="$marker" AZALEA_SMOKE_MODE="$mode" \
      timeout -k 2 15 unshare -rn -- "$@" 2>"$stderr_log" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -f "$marker" ] || [ "$(cat "$marker")" != ok ] || [ -s "$stderr_log" ]; then
      echo "Smoke failed for $bin ($mode), exit $rc" >&2
      cat "$stderr_log" >&2
      exit 1
    fi
    if [ "$strace_ok" -eq 1 ]; then
      [ -s "$trace_log" ] || { echo "Missing child trace" >&2; exit 1; }
      if grep -E '\{sa_family=AF_INET6?[,}]' "$trace_log" >&2; then
        echo "IP attempt in $bin ($mode)" >&2
        exit 1
      else
        [ "$?" -eq 1 ] || exit 1
      fi
      echo "Child IP-socket tracing ($bin, $mode) VERIFIED"
    else
      echo "Child IP-socket tracing ($bin, $mode) UNAVAILABLE (strace missing or denied)"
    fi
  done
done
```

## 5. Automated Contract Suite, Standalone Client Isolation & Dual-Endpoint PTY / OSC 52

Run the full suite against the same verified cache. Each runner isolates its individual scenarios with fresh XDG roots and a disposable `NVIM_APPNAME`. Headless editor assertions run after `VimEnter`. Reserve synthetic repositories for fault injection. Set `GIT_217` and `GIT_250` to absolute paths when those versions are available.

```sh
for bin in "$NVIM_0120" "$NVIM_0126"; do
  fresh_case
  NVIM_BIN="$bin" unshare -rn -- sh "$source_dir/tests/run.sh"
  for git_bin in "${GIT_217:-}" "${GIT_250:-}"; do
    [ -n "$git_bin" ] || continue
    fresh_case
    NVIM_BIN="$bin" GIT_BIN="$git_bin" unshare -rn -- sh "$source_dir/tests/install_spec.sh"
  done
  fresh_case
  NVIM_BIN="$bin" unshare -rn -- python3 "$source_dir/tests/pty_osc52_spec.py"
done
```

Report **Offline headless**, **PTY / OSC 52** and **Live LSP / external frontend** separately per [AGENTS.md](../../AGENTS.md). Record commands, exact versions, pass/fail results and reasons for unavailable checks. Live LSP and external frontends are outside v0.1.

### Offline headless acceptance

- **Startup and health**. Both plain startup and first-launch `nvim .` complete with zero IP attempts and zero stderr bytes. The directory opens in Oil. Health starts zero daemons and reports no errors in a clean install. Verify checks 1–6 independently of the Phase 6 Base UI gate. Exercise a direct child ignoring `SIGTERM` (escalation within 2,000 ms) and a descendant holding pipes open (report within 5,000 ms regardless of descendant reaping). Test project-specific tool bindings from two distinct project buffers, host-only installer resolution, broken overrides, `fzf >= 0.36.0` and unchanged global `PATH`.
- **Installer**. Cover drift of copy and symlink profiles, conflicting and disjoint paths including sibling installs sharing a missing parent, cross-filesystem swaps, temporary-directory overlap, contention including orphaned mutation children, and failure before publication. Restore with only the [minimal recovery tools](contracts/installer-cli.md#3-non-negotiable-invariants), without Git, Neovim or a working source manifest or lockfile. Verify archived content and POSIX modes, symlink targets, compatible additions, preserved personal data and conflicts involving ignored files, modes or protected Git state. Inject interruptions and retry each applicable transition in the [recovery table](data-model.md#25-hierarchical-kernel-released-contention-lock-exclusive-swap-containers--lifecycle-state-machine). Assert documented conflict outcomes, preservation of unowned directories and actionable recovery instructions.
- **Core and navigation**. Verify root selection including linked worktrees, deepest matching workspace and window-local cwd. Check inclusive large-file thresholds, below-limit controls, custom limits, plain-read guards and buffer/window restoration. Exercise guarded undo history, session save/load including cleanup failure, one shared terminal across tabs, clean Lua and plain-text symbol fallback, selective replacement and key ownership. Use separate launches for truecolor, low-color, malformed profiles and missing checkouts.
- **Base UI**. Run the same console fixture in a clean `-u NONE -i NONE --noplugin` process with only locked Devon and the fixture, Azalea absent from `runtimepath`, then inside Azalea with shared styling and progress. Record median and p95 refresh times for the 500-row, two-column table on each endpoint. Verify API level 1 and the nine required features, ASCII and Nerd Font presets, stable IDs on refresh and reorder, multilingual byte ranges, bounded logs, keyboard help, selection success and cancellation, and concurrent progress with literal percent signs. Exercise rapid filter input, submit, Escape, Ctrl-C, owner close and immediate `handle:cancel()` with exactly one completion and restored focus. Check Cancel-default confirmation and bound-record loss. Logs keep streaming during global input. [Base UI contract](contracts/base-ui-api.md)
- **Adapter diagnostics**. Require five component-specific `OK Base UI:` entries and zero Base UI warnings or errors for default setup. Test each disabled adapter separately in a fresh process with its flag set before first setup. Expect `INFO` for that adapter, no registration, and normal readiness for the other components. Verify idempotent setup and rejection of mixed reports using the [health contract](contracts/health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea).

### PTY / OSC 52 acceptance

On both endpoints capture direct PTY and tmux bytes for characterwise, linewise and blockwise explicit copies, cached paste preserving text and register type, no clipboard traffic for ordinary `yy`/`p` and zero default read queries. Record terminal and tmux settings. Resize with focus in the detail pane and in the open filter, checking `on_pane_rebind(name, winid)`, retained input and clean teardown.
