#!/bin/sh
# Cold means an empty XDG application cache. Leave OS filesystem caches alone.
set -eu
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated
fi
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
export AZALEA_ROOT="$root" NVIM_BIN="$(command -v "${NVIM_BIN:-nvim}")"
: "${AZALEA_PLUGIN_CACHE:?Set the plugin mirror directory}"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-timing.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-timing
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
unset VIMINIT EXINIT VIM VIMRUNTIME NVIM NVIM_LOG_FILE AZALEA_BACKUP_ROOT LUA_PATH LUA_CPATH LUA_INIT
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$tmp/project"
cd "$root"
sh install.sh --install --plugin-cache "$AZALEA_PLUGIN_CACHE"
if [ -n "${AZALEA_PARSER_CACHE:-}" ]; then
  "$NVIM_BIN" --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua
fi
cd "$tmp/project"
touch azalea_sample.cpp
"$NVIM_BIN" --version | head -1
for run in cold warm; do
  timeout -k 2 15 "$NVIM_BIN" --headless -i NONE --startuptime "$tmp/$run" \
    -c 'autocmd VimEnter * lua vim.schedule(function() vim.cmd("qa!") end)'
  awk -v mode="$run" '/--- NVIM STARTED ---/ {print mode, $1, "ms"; found=1} END {exit !found}' "$tmp/$run"
done
timeout -k 2 15 "$NVIM_BIN" --headless -i NONE -c 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/timing.lua")'
echo "First file picker result $(cat "$HOME/picker") ms"
cat "$HOME/browsing"
