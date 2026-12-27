#!/bin/sh
set -eu

if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated
fi
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
: "${AZALEA_PLUGIN_CACHE:?Prepare the locked plugins first}"
: "${AZALEA_PARSER_CACHE:?Prepare the grammar cache with scripts/parsers.lua --prepare}"
export NVIM_BIN="$(command -v "${NVIM_BIN:-nvim}")"
unset VIMINIT EXINIT VIM VIMRUNTIME NVIM NVIM_LOG_FILE AZALEA_BACKUP_ROOT LUA_PATH LUA_CPATH LUA_INIT
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-treesitter.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-test
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data with spaces"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$tmp/bin"
sh install.sh --install --plugin-cache "$AZALEA_PLUGIN_CACHE"

# The editor sees neither compilers nor a tree-sitter CLI or language server.
ln -s "$(command -v git)" "$tmp/bin/git"
verify() {
  (
    cd "$tmp"
    export AZALEA_PARSER_CASE="$1" AZALEA_ROOT="$root"
    timeout -k 2 30 env PATH="$tmp/bin" "$NVIM_BIN" --headless -i NONE \
      -c 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/treesitter_spec.lua")'
    test -f "$HOME/$1"
  )
}
build() {
  "$NVIM_BIN" --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua
}
verify missing
build
base="$XDG_DATA_HOME/$NVIM_APPNAME/azalea-parsers"
cp "$base/current.json" "$tmp/active"
# A compiler reporting success with an unloadable library must fail staging.
cat >"$tmp/bad-cc" <<'SH'
#!/bin/sh
while [ "$1" != -o ]; do shift; done
printf 'invalid parser\n' >"$2"
SH
chmod +x "$tmp/bad-cc"
if CC="$tmp/bad-cc" build >"$tmp/rejected" 2>&1; then
  echo "Invalid parser published" >&2
  exit 1
fi
cmp "$base/current.json" "$tmp/active"
verify ready
echo 'return { features = { mini_ai = true } }' >"$XDG_CONFIG_HOME/$NVIM_APPNAME/lua/azalea/local.lua"
verify mini
set -- "$base"/set.*
[ "$#" = 1 ]
printf '\n' >>"$1/queries/cpp/highlights.scm"
verify corrupt
