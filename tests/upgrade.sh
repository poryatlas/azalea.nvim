#!/bin/sh
# Exercise copy upgrades from both released versions with their original installers.
set -eu
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated
fi
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
export AZALEA_ROOT="$root" NVIM_BIN="${NVIM_BIN:-nvim}"
: "${AZALEA_PLUGIN_CACHE:?Prepare the locked plugin mirrors first}"
unset NVIM VIM VIMRUNTIME VIMINIT EXINIT NVIM_LOG_FILE AZALEA_BACKUP_ROOT LUA_PATH LUA_CPATH LUA_INIT
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-upgrade.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
# Compare diagnostics against the same physical paths used by the installer.
tmp=$(realpath -- "$tmp")
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-upgrade
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
config="$XDG_CONFIG_HOME/$NVIM_APPNAME"
plugins="$XDG_DATA_HOME/$NVIM_APPNAME/lazy"
backups="$XDG_STATE_HOME/azalea-backups"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$tmp/project"

# Pin the released commits so a moved or missing tag cannot change this test.
export_release() {
  mkdir "$tmp/$1"
  git -C "$root" archive "$2" install.sh init.lua lazy-lock.json lua >"$tmp/$1.tar"
  tar -xf "$tmp/$1.tar" -C "$tmp/$1"
}
export_release v01 fef532c89c25c21b00fcca5d79f9d69524ec7aa9
export_release v02 aca6bc4cce496ed2e0c372e8f1e13432f0f62d8f

check_install() {
  cmp "$1/init.lua" "$config/init.lua"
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

# v0.2 and v0.3 share a lockfile. Boot each copy to check the actual migration.
exercise() {
  export AZALEA_UPGRADE_CASE="$1"
  timeout -k 2 15 "$NVIM_BIN" --headless -i NONE \
    -c 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/upgrade.lua")' "$2"
  test -f "$HOME/passed"
  rm "$HOME/passed"
}
cd "$tmp/project"
git init -q
touch first.txt second.txt
profile="$config/lua/azalea/local.lua"
sessions="$XDG_STATE_HOME/$NVIM_APPNAME/azalea/sessions"
install_version "$tmp/v02" 16
echo 'return { features = { mini_ai = true } }' >"$tmp/profile"
cp "$tmp/profile" "$profile"
exercise oil .
exercise save first.txt
cp "$sessions"/*.vim "$tmp/checkpoint"

install_version "$root" 16
cmp "$tmp/profile" "$profile"
exercise azalea_project .
exercise load first.txt
cmp "$tmp/checkpoint" "$sessions"/*.vim
echo 'return { features = { mini_ai = true, oil = true } }' >"$profile"
exercise azalea_project .
exercise oil-key first.txt
# A later edit to the preserved profile must stop rollback before any swaps.
cp "$profile" "$tmp/edited"
rc=0
sh "$root/install.sh" --restore "$id" >"$tmp/conflict" 2>&1 || rc=$?
test "$rc" = 4 && grep -F "Changed published entry at $config" "$tmp/conflict" || {
  cat "$tmp/conflict" >&2
  exit 1
}
test "$(cat "$backups/$id/status")" = ready
cmp "$tmp/edited" "$profile"
cp "$tmp/profile" "$profile"

sh "$root/install.sh" --restore "$id"
test "$(cat "$backups/$id/status")" = restored
check_install "$tmp/v02" 16
cmp "$tmp/profile" "$profile"
exercise oil .
exercise load first.txt
cmp "$tmp/checkpoint" "$sessions"/*.vim
echo 'PASS v0.2.0 upgrade and rollback with profile, project session and Oil'
