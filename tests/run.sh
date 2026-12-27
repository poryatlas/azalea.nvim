#!/bin/sh
set -eu

root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
export AZALEA_ROOT="$root" NVIM_BIN="${NVIM_BIN:-nvim}" GIT_BIN="${GIT_BIN:-git}"
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated "$@"
fi
shift
unset VIMINIT EXINIT VIM VIMRUNTIME NVIM NVIM_LOG_FILE AZALEA_BACKUP_ROOT AZALEA_SCENARIO LUA_PATH LUA_CPATH LUA_INIT
usage() {
  echo "Usage: sh tests/run.sh [--unit | --core | --ui | --standalone | --editor | --install]" >&2
  exit 1
}
if [ "$#" = 0 ]; then
  for mode in --unit --core --ui --standalone --editor --install; do
    echo "Testing $mode ($NVIM_BIN)"
    sh "$root/tests/run.sh" --isolated "$mode"
  done
  exit 0
fi
[ "$#" = 1 ] || usage
if [ "$1" = --editor ]; then
  exec sh "$root/tests/editor.sh" --isolated
fi
if [ "$1" = --install ]; then
  exec dash "$root/tests/install_spec.sh" --isolated
fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-tests.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-test
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR"
case "${1:-}" in
  --unit)
    export AZALEA_TEST_SUITE=unit
    set -- -u NONE --noplugin --cmd 'lua vim.opt.rtp:prepend(vim.env.AZALEA_ROOT)'
    ;;
  --standalone)
    export AZALEA_TEST_SUITE=standalone
    : "${AZALEA_PLUGIN_CACHE:?Set a verified local mirror directory}"
    python3 "$root/tests/mirrors.py"
    sha=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["devon.nvim"]["commit"])' "$root/lazy-lock.json")
    export AZALEA_DEVON="$tmp/devon.nvim"
    "$GIT_BIN" --git-dir="$AZALEA_PLUGIN_CACHE/devon.nvim.git" archive "$sha" lua >"$tmp/devon.tar"
    mkdir "$AZALEA_DEVON"
    tar -C "$AZALEA_DEVON" -xf "$tmp/devon.tar"
    set -- -u NONE --noplugin --cmd 'lua vim.opt.rtp:prepend(vim.env.AZALEA_DEVON)'
    ;;
  --core | --ui)
    export AZALEA_TEST_SUITE=${1#--}
    : "${AZALEA_PLUGIN_CACHE:?Set a verified local mirror directory}"
    python3 "$root/tests/mirrors.py"
    sh "$root/install.sh" --install --plugin-cache "$AZALEA_PLUGIN_CACHE"
    if [ "$1" = --core ]; then set -- .; else set --; fi
    ;;
  *) usage ;;
esac
cd "$tmp"
timeout -k 2 120 "$NVIM_BIN" --headless -i NONE "$@" \
  -c 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/after_enter.lua")'
test -f "$HOME/passed"
