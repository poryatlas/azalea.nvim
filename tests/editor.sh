#!/bin/sh
# Validate real selection, loadability and rollback, including a Core-only cache.
set -eu
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- sh "$0" --isolated
fi
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
: "${AZALEA_PLUGIN_CACHE:?Prepare locked plugin mirrors first}"
export AZALEA_ROOT="$root" NVIM_BIN="$(command -v "${NVIM_BIN:-nvim}")" AZALEA_TEST_PATH="$PATH"
unset VIMINIT EXINIT VIM VIMRUNTIME NVIM NVIM_LOG_FILE AZALEA_BACKUP_ROOT AZALEA_SCENARIO LUA_PATH LUA_CPATH LUA_INIT AZALEA_TEST_GIT
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-editor.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-editor
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
export XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$tmp/mirrors" "$tmp/source"
cp -R "$root/lua" "$root/init.lua" "$root/lazy-lock.json" "$tmp/source/"
cd "$tmp"
profile=lua/azalea/local.lua
config=$XDG_CONFIG_HOME/$NVIM_APPNAME
plugins=$XDG_DATA_HOME/$NVIM_APPNAME/lazy
rm -f "source/$profile"
"$NVIM_BIN" --headless -u NONE -i NONE --noplugin -l /dev/stdin <<'LUA'
for _, plugin in ipairs(dofile("source/lua/azalea/plugin_manifest.lua")) do
  if plugin.tier == "core" then
    local mirror = plugin.name .. ".git"
    assert(vim.uv.fs_symlink(vim.env.AZALEA_PLUGIN_CACHE .. "/" .. mirror, "mirrors/" .. mirror))
  end
end
LUA
install_profile() {
  sh "$root/install.sh" --source "$tmp/source" --install "$@" >"$tmp/result" || {
    cat "$tmp/result" >&2
    exit 1
  }
  cat "$tmp/result"
  id=$(awk '/^Installed / { print $NF }' "$tmp/result")
  test -n "$id"
  cmp "$root/lazy-lock.json" "$config/lazy-lock.json"
}
exercise() {
  export AZALEA_TEST_SUITE=$1
  timeout -k 2 120 "$NVIM_BIN" --headless -i NONE \
    --cmd 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/smoke_pre.lua")' \
    -c 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/after_enter.lua")'
  test -f "$HOME/passed"
  rm "$HOME/passed"
}
install_profile --plugin-cache "$tmp/mirrors"
test "$(find "$plugins" -mindepth 1 -maxdepth 1 -type d | wc -l)" = 16
exercise git
AZALEA_TEST_GIT=$(command -v git)
export AZALEA_TEST_GIT
timeout -k 2 30 env SHELL=/bin/sh PATH="$tmp/empty" AZALEA_TEST_PATH="$tmp/empty" \
  "$NVIM_BIN" --headless -i NONE --cmd 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/smoke_pre.lua")' \
  -c 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/after_enter.lua")'
rm "$HOME/passed"
unset AZALEA_TEST_GIT
exercise language
sh "$root/install.sh" --restore "$id"
test ! -e "$config" && test ! -e "$plugins"
echo 'return { features = { quicker = true, mini_ai = true } }' >"source/$profile"
if sh "$root/install.sh" --source "$tmp/source" --install --symlink --plugin-cache "$tmp/mirrors" >"$tmp/fail" 2>&1; then
  echo "Installed without the selected Quicker mirror" >&2
  exit 1
fi
grep 'Missing mirror .*quicker.nvim' "$tmp/fail"
test ! -e "$config" && test ! -e "$plugins"
# Matching HEAD is insufficient. Exercise a selected lazy module that fails
# only when required by the exact profile, before any destination is touched.
mkdir -p broken/lua/quicker
git init -q broken
printf '%s\n' 'error("quicker fixture failed to load")' >broken/lua/quicker/init.lua
git -C broken add lua
git -C broken -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'test: fail during require'
git clone -q --bare broken mirrors/quicker.nvim.git
pin=$(git -C broken rev-parse HEAD)
sed "/\"quicker\\.nvim\":/s/[0-9a-f]\\{40\\}/$pin/" "$root/lazy-lock.json" >source/lazy-lock.json
if sh "$root/install.sh" --source "$tmp/source" --install --symlink --plugin-cache "$tmp/mirrors" >"$tmp/fail" 2>&1; then
  echo "Installed an unloadable selected plugin" >&2
  exit 1
fi
grep -F 'quicker fixture failed to load' "$tmp/fail"
test ! -e "$config" && test ! -e "$plugins"
cp "$root/lazy-lock.json" source/
mv mirrors/quicker.nvim.git broken.git
ln -s "$AZALEA_PLUGIN_CACHE/quicker.nvim.git" "$tmp/mirrors/"
install_profile --symlink --plugin-cache "$tmp/mirrors"
test -L "$config" && test -d "$plugins/quicker.nvim" && test ! -e "$plugins/mason.nvim"
test "$(find "$plugins" -mindepth 1 -maxdepth 1 -type d | wc -l)" = 17
sh "$root/install.sh" --restore "$id"
test ! -e "$plugins/quicker.nvim"
# An upgrade in copy mode selects the existing installation's profile.
mkdir -p "$config"
cp -R source/lua source/init.lua "$config/"
cat > "$config/$profile" <<'LUA'
return { features = {
  mini_ai = true, mini_pairs = true, mini_tabline = true, mini_notify = true,
  ts_comments = true, quicker = true, treesitter_context = true, render_markdown = true,
  aerial = true, fidget = true, lazydev = true, clangd_extensions = true,
  friendly_snippets = true, nvim_lint = true, codediff = true, mason = true,
} }
LUA
cp "$config/$profile" prior
install_profile --plugin-cache "$AZALEA_PLUGIN_CACHE"
test "$(find "$plugins" -mindepth 1 -maxdepth 1 -type d | wc -l)" = 28
exercise optional
sh "$root/install.sh" --restore "$id"
test ! -e "$plugins"
cmp prior "$config/$profile"
echo 'PASS Core-only, selective symlink, all opt-ins, isolation and rollback'
