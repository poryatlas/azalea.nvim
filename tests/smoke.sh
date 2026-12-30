#!/bin/sh
# Each mode boots its own fresh copy. Only the editor process tree is traced.
set -eu
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated "$@"
fi
shift
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
: "${AZALEA_PLUGIN_CACHE:?Set the absolute path to 28 preverified bare mirrors}"
export NVIM_BIN="${NVIM_BIN:-nvim}" GIT_BIN="${GIT_BIN:-git}"
unset NVIM VIM VIMRUNTIME VIMINIT EXINIT AZALEA_BACKUP_ROOT NVIM_LOG_FILE LUA_PATH LUA_CPATH LUA_INIT
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-smoke.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
export AZALEA_SMOKE_PRE="$root/tests/smoke_pre.lua" AZALEA_SMOKE_POST="$root/tests/smoke_post.lua"
trace_calls=trace=connect,sendto,sendmsg,sendmmsg
can_trace=0
if command -v strace >/dev/null && strace -f -s 0 -e "$trace_calls" -o /dev/null true 2>/dev/null; then
  can_trace=1
fi

smoke() {
  mode=$1
  case "$mode" in
    startup | health) set -- ;;
    project | oil) set -- . ;;
    *)
      echo "usage: sh tests/smoke.sh [startup|project|health] ..." >&2
      exit 1
      ;;
  esac
  run=$(mktemp -d "$tmp/$mode.XXXXXXXX")
  export HOME="$run/home" XDG_RUNTIME_DIR="$run/run" NVIM_APPNAME=azalea-smoke
  export XDG_CONFIG_HOME="$run/config" XDG_DATA_HOME="$run/data"
  export XDG_CONFIG_DIRS="$run/config-dirs" XDG_DATA_DIRS="$run/data-dirs"
  export XDG_STATE_HOME="$run/state" XDG_CACHE_HOME="$run/cache"
  mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$run/project"
  cd "$run/project"
  python3 "$root/tests/mirrors.py"
  sh "$root/install.sh" --install --plugin-cache "$AZALEA_PLUGIN_CACHE"
  profile="$XDG_CONFIG_HOME/$NVIM_APPNAME/lua/azalea/local.lua"
  [ ! -e "$profile" ] && [ ! -L "$profile" ] || exit 1
  export AZALEA_SMOKE_MODE="$mode" AZALEA_SMOKE_MARKER="$run/ok"
  set -- "$NVIM_BIN" --headless -i NONE \
    --cmd 'lua dofile(assert(vim.env.AZALEA_SMOKE_PRE))' \
    -c 'lua dofile(assert(vim.env.AZALEA_SMOKE_POST))' "$@"
  if [ "$can_trace" = 1 ]; then
    set -- strace -f -s 0 -e "$trace_calls" -o "$run/trace" -- "$@"
  fi
  rc=0
  timeout -k 2 15 "$@" 2>"$run/stderr" || rc=$?
  if [ "$rc" -ne 0 ] || [ ! -f "$run/ok" ] || [ "$(cat "$run/ok")" != ok ] || [ -s "$run/stderr" ]; then
    echo "Smoke failed for $NVIM_BIN ($mode), exit $rc" >&2
    cat "$run/stderr" >&2
    exit 1
  fi
  if [ "$can_trace" = 1 ]; then
    [ -s "$run/trace" ] || {
      echo "Missing child trace" >&2
      exit 1
    }
    if grep -E '\{sa_family=AF_INET6?[,}]' "$run/trace" >&2; then
      echo "IP attempt in $NVIM_BIN ($mode)" >&2
      exit 1
    else
      [ "$?" -eq 1 ] || exit 1
    fi
    echo "Child IP-socket tracing ($NVIM_BIN, $mode) VERIFIED"
  else
    echo "Child IP-socket tracing ($NVIM_BIN, $mode) UNAVAILABLE (strace missing or denied)"
  fi
}
[ "$#" -gt 0 ] || set -- startup
for mode; do
  smoke "$mode"
done
