# Quickstart Validation Guide: Azalea v0.1 Foundation

**Feature**: [spec.md](spec.md) | **Plan**: [plan.md](plan.md) | **Contracts**: [installer-cli.md](contracts/installer-cli.md) · [base-ui-api.md](contracts/base-ui-api.md) · [local-config-schema.md](contracts/local-config-schema.md) · [health-and-core.md](contracts/health-and-core.md)

Use this guide to validate `v0.1` end-to-end across all verification tiers without modifying your active personal Neovim configuration.

---

## 1. Prerequisites & Explicit Endpoint Variables

Set and verify both supported Neovim executables before running checks (for older-glibc Linux servers such as glibc 2.32, point to isolated source-built binaries):

```sh
NVIM_0120="${NVIM_0120:-$HOME/.cache/azalea-dev/nvim-0.12.0/bin/nvim}"
NVIM_0126="${NVIM_0126:-$HOME/.cache/azalea-dev/nvim-0.12.6/bin/nvim}"
[ -x "$NVIM_0120" ] || { echo "Missing NVIM_0120: $NVIM_0120" >&2; exit 1; }
[ -x "$NVIM_0126" ] || { echo "Missing NVIM_0126: $NVIM_0126" >&2; exit 1; }
```

- Required host utilities: `git` (`2.17+` tested; optionally set `GIT_217` / `GIT_250` for dual-Git testing), `flock`, `rg`, `fd`, `fzf`, `stylua` (`2.1.0`), `sh`, `python3`, `unshare` (network-isolated startup), `timeout` (external launch watchdog), `tmux` (PTY/OSC 52), and optional `strace` (kernel-level child outbound-socket observation).
- The provisioning and Base UI suites require the nine foundation pins, including the peeled commit SHA of the published `poryatlas/devon.nvim` `v0.1.0` tag in `lazy-lock.json`. [Research D1](research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson)

## 2. Static & Guardrail Checks

From the repository root (validate every shell script and hook individually — `sh -n` checks only its first file operand):

```sh
stylua --check .
for script in \
  install.sh \
  tests/run.sh \
  tests/install_spec.sh \
  .githooks/pre-commit \
  .githooks/commit-msg \
  .githooks/pre-push; do
  [ -f "$script" ] && sh -n "$script"
done
.githooks/pre-commit --check-tracked-paths
.githooks/pre-commit --check-tracked-secrets
git diff --check
```

**Expected outcome**: All commands exit `0` with zero formatting, syntax, whitespace, or guardrail violations.

## 3. Installer Readiness, Staged Copy/Symlink & Restore Validation

Run against disposable XDG directories so your personal `~/.config/nvim` stays untouched (`tmp_root` may reside under `TMPDIR`; `install.sh` creates a disjoint sibling workdir under `TMPDIR` and verifies disjointness against that actual workdir before writing):

```sh
tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/azalea-v01-check.XXXXXX")
export XDG_CONFIG_HOME="$tmp_root/config"
export XDG_DATA_HOME="$tmp_root/data"
export XDG_STATE_HOME="$tmp_root/state"
export XDG_CACHE_HOME="$tmp_root/cache"
export NVIM_APPNAME="azalea-test"

# 1. Write-free read-only readiness check (initially absent XDG dirs MUST remain absent)
sh install.sh --check --nvim "$NVIM_0126"
for d in "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"; do
  [ ! -e "$d" ] || { echo "Read-only --check created live XDG path: $d" >&2; exit 1; }
done

# 2. Default staged copy install (prints backup restore ID)
sh install.sh --install --nvim "$NVIM_0126"

# 3. Restore back to recorded prior state
sh install.sh --restore "<printed-backup-id>" --nvim "$NVIM_0126"

# 4. Symlink install mode
sh install.sh --install --symlink --nvim "$NVIM_0126"
```

**Expected outcomes**:
- `--check` exits `0` without creating any live XDG files (including `nvim.log`).
- `--install` validates `TMPDIR` placement, reserves an exclusive workdir and verifies its disjointness, runs Phase A profile-independent probes, acquires sorted hierarchical kernel-released `flock` locks under `/tmp/azalea-locks-uid-<uid>/` (`-s` ancestors / `-x` config leaf, plugin parent, and all selected plugin leaves; lock FDs closed in probe/staging children and retained across live-mutation children), runs Phase B `toolchains.resolve` validation against the locked profile snapshot, runs two-pass verification (clean defaults covering all 9 pinned v0.1 checkouts + exact replacement with preserved installed `local.lua`, excluding source-checkout `local.lua`), creates checksummed backups (`manifest.tsv`, `parents.tsv`, full-tree + `.git` `published.tsv`, `swap.tsv`), and publishes via pre-journaled atomic `mkdir` same-filesystem swap containers (`W/old`, `W/new`) and ordered `phase=cleanup` teardown, leaving `lazy-lock.json` byte-for-byte unchanged.
- `--restore <id>` reads backup-recorded paths with zero temp files BEFORE validating `TMPDIR`, reserving/checking the workdir, and running Phase A probes, acquires hierarchical locks covering backup + recorded leaves + plugin parent, revalidates backup `status` (`ready`/`restoring`) and checksums under lock, preflights all destinations against full-tree + `.git` `published.tsv` and exact `swap.tsv` records (using removal-only swap for `prior_kind=absent`, decoded `prior_link_target` recreation for `prior_kind=symlink`, marking absent `phase=cleanup` rows `done`, preserving any markerless directory untouched, rebuilding incomplete `W/restore` in `staging`, validating `install` pre-first-rename `swapping`, validating restored `D` on post-second-rename retries, and validating `W/old` strictly by recorded `op`), recovers prior `absent`/`dir`/`file`/`symlink` entries (including relative and dangling symlinks), keeps post-install undo history, saved sessions, and unrelated/compatible user files intact, and reports irreconcilable conflicts cleanly with exit `4` and backup preserved.

## 4. Network-Isolated Post-`VimEnter` Startup, Oil & Health Smoke (Both Endpoints)

Split startup verification into two phases matching `.github/workflows/ci.yml`:
1. **`smoke_pre.lua` (`--cmd`, strictly BEFORE `init.lua`)**: Intercepts actual Lua IP connect/send/resolve operations (`tcp:connect`, `udp:connect`/`send`/`try_send`, `vim.uv.tcp_connect`, `vim.uv.udp_connect`/`udp_send`/`udp_try_send`, `vim.uv.getaddrinfo`, `vim.uv.getnameinfo`) — allowing idle handle allocation+close and local offline binaries such as `git --version` without false positives.
2. **`smoke_post.lua` (`-c`, strictly AFTER `init.lua` registers its `VimEnter` hooks, BEFORE `VimEnter` fires)**: Drains scheduled startup callbacks before asserting readiness, writing the success marker, and exiting.
3. **External launch watchdog, exit-status verification & sockaddr-only child tracing**: Wraps launch with `timeout -k 2 15 unshare -rn -- ...` and checks the `timeout` process exit status (`[ "$rc" -eq 0 ]`) BEFORE accepting the marker or printing `VERIFIED`; when `strace -f -s 0` is permitted inside `unshare -rn`, traces `connect,sendto,sendmsg,sendmmsg` with `-s 0` (suppressing payload strings so literal text like `"AF_INET"` sent over a local Unix socket never triggers a false positive) and matches only decoded destination address families (`sa_family=AF_INET` / `sa_family=AF_INET6`); when `strace -f` is unavailable, reports child IP-socket tracing explicitly as unavailable instead of hiding the gap.

```sh
cat >"$tmp_root/smoke_pre.lua" <<'LUA'
-- Loaded via --cmd strictly BEFORE init.lua executes: observe actual IP connect/send/resolve ops.
local mode = vim.env.AZALEA_SMOKE_MODE or "startup"
_G.__azalea_smoke_pre_ran = true
_G.__azalea_net_attempts = {}

local function record_ip(op)
  if mode == "startup" then
    table.insert(_G.__azalea_net_attempts, op)
  end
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
    if mode == "startup" then
      local hits = _G.__azalea_net_attempts or {}
      assert(#hits == 0, "outbound IP operation attempted: " .. table.concat(hits, ", "))
    elseif mode == "oil" then
      assert(vim.bo.filetype == "oil", "expected oil filetype, got: " .. tostring(vim.bo.filetype))
    elseif mode == "health" then
      local t0 = vim.uv.hrtime()
      vim.cmd("silent checkhealth azalea")
      local elapsed_ms = math.floor((vim.uv.hrtime() - t0) / 1e6)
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
      assert(not report:find("ERROR", 1, true), "unexpected health ERROR:\n" .. report)
    end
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
    marker="$tmp_root/ok-${mode}.marker"
    stderr_log="$tmp_root/stderr-${mode}.log"
    trace_log="$tmp_root/strace-${mode}.log"
    rm -f "$marker" "$stderr_log" "$trace_log"
    target_arg=""
    [ "$mode" = "oil" ] && target_arg="."
    rc=0
    if [ "$mode" = "startup" ] && [ "$strace_ok" -eq 1 ]; then
      AZALEA_SMOKE_MARKER="$marker" AZALEA_SMOKE_MODE="$mode" \
        timeout -k 2 15 unshare -rn -- strace -f -s 0 -e trace=connect,sendto,sendmsg,sendmmsg -o "$trace_log" -- \
        "$bin" --headless -i NONE \
        --cmd "luafile $tmp_root/smoke_pre.lua" \
        -c "luafile $tmp_root/smoke_post.lua" $target_arg 2>"$stderr_log" || rc=$?
      [ "$rc" -eq 0 ] || { echo "Smoke failed for $bin ($mode) with exit $rc" >&2; cat "$stderr_log" >&2; exit 1; }
      if grep -E '\{sa_family=AF_INET6?[,}]' "$trace_log" >/dev/null 2>&1; then
        echo "Process/child attempted IP socket during startup ($bin):" >&2
        grep -E '\{sa_family=AF_INET6?[,}]' "$trace_log" >&2
        exit 1
      fi
      echo "Child IP-socket tracing ($bin): VERIFIED (strace -f -s 0)"
    else
      AZALEA_SMOKE_MARKER="$marker" AZALEA_SMOKE_MODE="$mode" \
        timeout -k 2 15 unshare -rn -- \
        "$bin" --headless -i NONE \
        --cmd "luafile $tmp_root/smoke_pre.lua" \
        -c "luafile $tmp_root/smoke_post.lua" $target_arg 2>"$stderr_log" || rc=$?
      [ "$rc" -eq 0 ] || { echo "Smoke failed for $bin ($mode) with exit $rc" >&2; cat "$stderr_log" >&2; exit 1; }
      if [ "$mode" = "startup" ]; then
        echo "Child IP-socket tracing ($bin): UNAVAILABLE (strace -f not permitted in this environment)"
      fi
    fi
    [ -f "$marker" ] || { echo "Missing success marker for $bin ($mode)" >&2; exit 1; }
    [ ! -s "$stderr_log" ] || { echo "Non-empty stderr for $bin ($mode):" >&2; cat "$stderr_log" >&2; exit 1; }
  done
done
```

## 5. Automated Contract Suite, Standalone Client Isolation & Dual-Endpoint PTY / OSC 52

Run the full automated suite on **both** Neovim `0.12.0` and `0.12.6`:

```sh
# 1. Offline headless contract suite (core, Base UI, standalone zero-Azalea fixture, offline installer suite)
#    tests/run.sh populates a local --plugin-cache mirror. It runs tests/fixtures/standalone_console.lua
#    with only pinned Devon in a clean process (-u NONE -i NONE --noplugin, empty XDG roots), then inside Azalea.
NVIM_BIN="$NVIM_0120" sh tests/run.sh
NVIM_BIN="$NVIM_0126" sh tests/run.sh

# Optional: exercise installer explicitly on both Git 2.17 and Git 2.50 when available
[ -n "${GIT_217:-}" ] && NVIM_BIN="$NVIM_0126" GIT_BIN="$GIT_217" sh tests/install_spec.sh
[ -n "${GIT_250:-}" ] && NVIM_BIN="$NVIM_0126" GIT_BIN="$GIT_250" sh tests/install_spec.sh

# 2. Direct PTY & tmux OSC 52 + PTY terminal resize checks on BOTH endpoints
NVIM_BIN="$NVIM_0120" python3 tests/pty_osc52_spec.py
NVIM_BIN="$NVIM_0126" python3 tests/pty_osc52_spec.py
```

**Expected outcomes**:
- Both `0.12.0` and `0.12.6` pass startup (`0` errors, `0` stderr bytes, `0` attempted IP operations from `init.lua` through drained post-`VimEnter`, plus child `strace -f` IP-socket check or explicit `UNAVAILABLE` report), Oil first-launch check, and `:checkhealth azalea` (`<= 5,000 ms`, `0` `ERROR` lines, `0` daemons started).
- `tests/run.sh` passes core contracts (SSH copy-only OSC 52, largefile thresholds + `:AzaleaPlainRead` `:edit` buffer/window restoration, guarded `<leader>uu` opening `:Undotree`, single reusable `<leader>tt` across tabs, clean-Lua & plain-text `<leader>fs` fallback when `locals` query is absent, `toolchains.resolve` broken-override halt, `SIGTERM`-ignoring slow-probe health escalation & reap within `<= 2s` / `<= 5s`) and installer negative/contention/config-equals-plugin-leaf/nested-ancestor-descendant/sibling-non-contention/cross-env-lock/`SIGKILL`-staging-vs-live-mutation-lock/restore-`TMPDIR`-in-original-dest/populated-dir-swap/`prior_kind=absent`-removal-branch/`prior_kind=symlink`-recreation/`install`-pre-first-rename-`swapping`/retry-in-`staging`-between-renames-post-second-rename-and-`cleanup`/markerless-and-recreated-inode-dir-preservation/`.gitignore`-file-and-`.git`-state-restore-conflict/cross-filesystem tests.
- The Base UI suite verifies Devon's stable-ID tree refresh, pane rebinding, multilingual byte-range tables, bounded logs, `g?` help, prompt changes outside textlock, fast input, immediate cancellation, Cancel-default confirmation, and concurrent progress with `%` statusline escaping. Logs keep streaming during global `mini.input`, and `fzf-lua` reports Escape cancellation exactly once. The same client fixture passes with only Devon and inside Azalea, where it inherits the host theme and shares its progress segment. [Base UI contract](contracts/base-ui-api.md)
- PTY tests on both endpoints capture outgoing OSC 52 copy bytes for `v`/`V`/`b` selections, `0` clipboard read queries under default settings, and Devon layout reflow when focus is inside the detail pane or filter prompt.
- Report **Offline headless**, **PTY / OSC 52**, and **Live LSP / external frontend** (unavailable in v0.1) results separately per [AGENTS.md](../../AGENTS.md).
