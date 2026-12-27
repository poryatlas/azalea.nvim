#!/bin/sh
# Restore a real v0.1.0 installation and then its original pre-install state.
set -eu
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated
fi
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
: "${AZALEA_PLUGIN_CACHE:?Prepare the locked plugin mirrors first}"
unset NVIM VIM VIMRUNTIME VIMINIT EXINIT NVIM_LOG_FILE AZALEA_BACKUP_ROOT LUA_PATH LUA_CPATH LUA_INIT
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-upgrade.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-upgrade
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
config="$XDG_CONFIG_HOME/$NVIM_APPNAME"
plugins="$XDG_DATA_HOME/$NVIM_APPNAME/lazy"
backups="$XDG_STATE_HOME/azalea-backups"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$tmp/v01"

# Use the released commit directly so a moved or missing tag cannot change this test.
git -C "$root" archive fef532c89c25c21b00fcca5d79f9d69524ec7aa9 \
  install.sh init.lua lazy-lock.json lua >"$tmp/v01.tar"
tar -xf "$tmp/v01.tar" -C "$tmp/v01"

check_install() {
  cmp "$1/lazy-lock.json" "$config/lazy-lock.json"
  test "$(find "$plugins" -mindepth 1 -maxdepth 1 -type d | wc -l)" = "$2"
}
install_version() {
  sh "$1/install.sh" --install >"$tmp/out" || { cat "$tmp/out" >&2; exit 1; }
  cat "$tmp/out"
  id=$(awk '/^Installed / { print $NF }' "$tmp/out")
  test -n "$id"
  test "$(cat "$backups/$id/status")" = ready
  check_install "$1" "$2"
}

install_version "$tmp/v01" 9
original=$id
install_version "$root" 16
test "$id" != "$original"

# The new installer must understand both versions of the backup manifest.
sh "$root/install.sh" --restore "$id"
test "$(cat "$backups/$id/status")" = restored
check_install "$tmp/v01" 9
sh "$root/install.sh" --restore "$original"
test "$(cat "$backups/$original/status")" = restored
test ! -e "$config"
test ! -L "$config"
test ! -e "$plugins"
test ! -L "$plugins"
echo 'PASS v0.1.0 upgrade and both restores'
