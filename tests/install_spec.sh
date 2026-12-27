#!/bin/sh
set -eu
if [ "${1:-}" != --isolated ]; then
  exec unshare -rn -- dash "$0" --isolated
fi
root=$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)
export NVIM_BIN="${NVIM_BIN:-nvim}" GIT_BIN="${GIT_BIN:-git}"
: "${AZALEA_PLUGIN_CACHE:?Use preverified local mirrors}"
unset NVIM VIM VIMRUNTIME EXINIT VIMINIT NVIM_LOG_FILE AZALEA_BACKUP_ROOT LUA_PATH LUA_CPATH LUA_INIT
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-contract.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

fail() {
  echo "FAIL: $*" >&2
  test ! -f "$case_dir/out" || tail -25 "$case_dir/out" >&2
  exit 1
}
fresh() {
  case_dir=$(mktemp -d "$tmp/case.XXXXXXXX")
  source_dir=$case_dir/source
  export HOME=$case_dir/home XDG_RUNTIME_DIR=$case_dir/run NVIM_APPNAME=azalea-test
  export XDG_CONFIG_HOME=$case_dir/config XDG_DATA_HOME=$case_dir/data
  export XDG_CONFIG_DIRS="$case_dir/config-dirs" XDG_DATA_DIRS="$case_dir/data-dirs"
  export XDG_STATE_HOME=$case_dir/state XDG_CACHE_HOME=$case_dir/cache
  config=$XDG_CONFIG_HOME/$NVIM_APPNAME
  plugins=$XDG_DATA_HOME/$NVIM_APPNAME/lazy
  backup_root=$XDG_STATE_HOME/azalea-backups
  mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR" "$source_dir"
  cp -a "$root"/init.lua "$root"/install.sh "$root"/lazy-lock.json "$root"/lua "$source_dir/"
  rm -f "$source_dir/lua/azalea/local.lua"
}
expect() {
  want=$1
  shift
  rc=0
  dash "$root/install.sh" --source "$source_dir" "$@" >"$case_dir/out" 2>&1 || rc=$?
  [ "$rc" = "$want" ] || fail "expected $want, got $rc for $*"
}
install_ok() {
  expect 0 --install "$@"
  backup=$(find "$backup_root" -mindepth 1 -maxdepth 1 -type d | sort | tail -1)
  id=${backup##*/}
  grep -F "$id" "$case_dir/out" >/dev/null || fail 'no backup id'
  [ "$(cat "$backup/status")" = ready ] || fail 'backup not ready'
  cmp "$root/lazy-lock.json" "$source_dir/lazy-lock.json"
}
boot() {
  export AZALEA_BOOT=$1
  timeout -k 2 15 "$NVIM_BIN" --headless -i NONE \
    --cmd 'lua _G.notes={}; vim.notify=function(msg) table.insert(notes,msg) end' \
    -c 'autocmd VimEnter * lua vim.schedule(function() local ok=vim.v.errmsg=="" and (vim.env.AZALEA_BOOT=="ok" and vim.g.azalea_provisioned and #notes==0 or vim.env.AZALEA_BOOT=="missing" and vim.g.azalea_provisioned==false and #notes==1 and notes[1]:find("sh install.sh %-%-install") and notes[1]:find("flash.nvim",1,true)); if not ok then print(vim.inspect(notes)); vim.cmd("cquit 1") end; vim.fn.writefile({"ok"},vim.env.HOME.."/boot"); vim.cmd("qa!") end)' \
    >"$case_dir/boot-log" 2>&1 || {
    cat "$case_dir/boot-log"
    fail "boot $1"
  }
  [ ! -s "$case_dir/boot-log" ] && [ -f "$HOME/boot" ] || fail "unclean $1 boot"
  rm "$HOME/boot"
}
fresh
python3 "$root/tests/mirrors.py"
for flag in '' --symlink; do
  fresh
  expect 0 --check $flag
  for x in "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"; do
    [ ! -e "$x" ] || fail "--check wrote $x"
  done
done

# Two different trusted profiles. Only the one that will run may affect readiness.
fresh
mkdir -p "$config/lua/azalea"
cp "$source_dir/init.lua" "$config/"
cp "$source_dir/lua/azalea/plugin_manifest.lua" "$config/lua/azalea/"
profile=lua/azalea/local.lua
printf 'return {toolchains={rg="%s"}}\n' "$(command -v rg)" >"$config/$profile"
cp "$config/$profile" "$case_dir/installed"
echo 'return {toolchains={rg="/no/such/tool"}}' >"$source_dir/$profile"
expect 0 --check
expect 2 --check --symlink
expect 2 --install --symlink
printf '#!/bin/sh\necho 0.35.0\n' >"$case_dir/old"
chmod +x "$case_dir/old"
printf 'return {toolchains={fzf="%s"}}\n' "$case_dir/old" >"$source_dir/$profile"
expect 2 --check --symlink
# A system plugin must never enter the installer's disposable stage.
mkdir -p "$case_dir/foreign/$NVIM_APPNAME/plugin" "$case_dir/foreign/$NVIM_APPNAME/site/plugin"
for directory in "$case_dir/foreign/$NVIM_APPNAME/plugin" "$case_dir/foreign/$NVIM_APPNAME/site/plugin"; do
  echo 'error("host plugin entered staged probe")' >"$directory/foreign.lua"
done
XDG_CONFIG_DIRS="$case_dir/foreign" XDG_DATA_DIRS="$case_dir/foreign" install_ok
cmp "$config/$profile" "$case_dir/installed"
echo 'return {icon_style="glyph"}' >"$source_dir/$profile"
install_ok --symlink
grep -F local.lua "$case_dir/out" >/dev/null || fail 'no profile notice'
[ "$(readlink "$config")" = "$source_dir" ]
boot ok
mv "$plugins/flash.nvim" "$case_dir/saved"
boot missing
mkdir -p "$plugins/flash.nvim/lua"
boot missing
rmdir "$plugins/flash.nvim/lua" "$plugins/flash.nvim"
mv "$case_dir/saved" "$plugins/flash.nvim"
expect 0 --restore "$id"
cmp "$config/$profile" "$case_dir/installed"

# Resolve an external profile relative to its installed location. The
# archived symlink still needs its exact original target on restore.
fresh
mkdir -p "$config/lua/azalea" "$XDG_CONFIG_HOME/profiles"
cp "$source_dir/init.lua" "$config/"
cp "$source_dir/lua/azalea/plugin_manifest.lua" "$config/lua/azalea/"
echo 'return {icon_style="glyph"}' >"$XDG_CONFIG_HOME/profiles/local.lua"
link=../../../profiles/local.lua
ln -s "$link" "$config/$profile"
install_ok
cmp "$XDG_CONFIG_HOME/profiles/local.lua" "$config/$profile"
[ "$(readlink "$backup/archive/config/$profile")" = "$link" ]
expect 0 --restore "$id"
[ "$(readlink "$config/$profile")" = "$link" ]
cmp "$XDG_CONFIG_HOME/profiles/local.lua" "$config/$profile"

fresh
mkdir -p "$config" "$plugins/mini.nvim" "$XDG_STATE_HOME/$NVIM_APPNAME/undo" "$XDG_CACHE_HOME/$NVIM_APPNAME"
echo history >"$XDG_STATE_HOME/$NVIM_APPNAME/undo/history"
echo cache >"$XDG_CACHE_HOME/$NVIM_APPNAME/test"
odd=$(printf 'tab\t%%\\\nend\n.')
odd=${odd%.}
echo prior >"$config/$odd"
ln -s -- "$odd" "$plugins/oil.nvim"
ln -s ../missing "$plugins/devon.nvim"
echo file >"$plugins/lazy.nvim"
echo previous >"$plugins/mini.nvim/old"
expect 4 --install --backup-root "$config/backups"
expect 4 --install --backup-root "$source_dir/backups"
TMPDIR=$config expect 4 --install
mkfifo "$config/pipe"
expect 4 --install
rm "$config/pipe"
if [ -w /dev/shm ] && [ "$(df -Pk /dev/shm | awk 'END {print $4}')" -gt 200000 ]; then
  TMPDIR=/dev/shm install_ok
else
  install_ok
fi
TMPDIR=$config expect 4 --restore "$id"
echo extra >"$config/notes"
chmod u+x "$backup/archive/config/$odd"
expect 4 --restore "$id"
chmod u-x "$backup/archive/config/$odd"
# A conflict at the last restoration target must not change any other destination.
cp -p "$config/init.lua" "$case_dir/good"
echo bad >>"$config/init.lua"
expect 4 --restore "$id"
[ -d "$plugins/lazy.nvim" ]
[ "$(cat "$backup/status")" = ready ]
cp -p "$case_dir/good" "$config/init.lua"
p=$plugins/mini.nvim
for extra in .git/unexpected .git/objects/notes .git/objects/pack/notes unexpected .git/refs/stash .git/refs/heads/new .git/refs/tags/new; do
  mkdir -p "$p/$(dirname "$extra")"
  cat "$p/.git/HEAD" >"$p/$extra"
  expect 4 --restore "$id"
  cmp "$p/.git/HEAD" "$p/$extra"
  [ "$(cat "$backup/status")" = ready ]
  rm "$p/$extra"
done
"$GIT_BIN" -C "$p" status --porcelain >/dev/null
# A staged edit can be the user's only remaining copy of a change.
file=lua/mini/init.lua
cp -p "$p/$file" "$case_dir/plain"
echo '-- staged only' >>"$p/$file"
"$GIT_BIN" -C "$p" add -- "$file"
cp -p "$case_dir/plain" "$p/$file"
expect 4 --restore "$id"
[ "$(cat "$backup/status")" = ready ] || fail "staged changes allowed partial restore"
"$GIT_BIN" -C "$p" show ":$file" | tail -1 | grep -q 'staged only' || fail "lost staged content"
"$GIT_BIN" -C "$p" reset -q HEAD -- "$file"
touch "$p/$file"
"$GIT_BIN" -C "$p" status --porcelain >/dev/null
"$GIT_BIN" -C "$p" update-index --index-version 4
# An earlier development backup cannot establish whether an index is clean.
cp "$backup/published.tsv" "$case_dir/published"
cp "$backup/checksums.sha256" "$case_dir/checksums"
awk -F '\t' '$5!="git_index"' "$case_dir/published" >"$backup/published.tsv"
(cd "$backup" && sha256sum manifest.tsv parents.tsv published.tsv >checksums.sha256)
expect 4 --restore "$id"
grep -q 'missing Git index baseline' "$case_dir/out" || fail "missing legacy backup diagnostic"
[ "$(cat "$backup/status")" = ready ] || fail "unverified backup allowed partial restore"
cp "$case_dir/published" "$backup/published.tsv"
cp "$case_dir/checksums" "$backup/checksums.sha256"
"$GIT_BIN" -C "$p" pack-refs --all
# Git 2.53 can rewrite .git/shallow during repack. Use the installer's
# umask for the benign refresh and test protected mode changes separately.
(umask 077; "$GIT_BIN" -C "$p" repack -adq)
if [ -f "$p/.git/shallow" ]; then
  chmod u+x "$p/.git/shallow"
  expect 4 --restore "$id"
  chmod u-x "$p/.git/shallow"
fi
# A repack can generate the dumb-HTTP ref advertisement. Protect other data.
cp -p "$p/.git/info/refs" "$case_dir/server-refs"
echo personal >"$p/.git/info/refs"
expect 4 --restore "$id"
cp -p "$case_dir/server-refs" "$p/.git/info/refs"
cp -p "$p/.git/config" "$case_dir/gitconfig"
echo '# edit' >>"$p/.git/config"
expect 4 --restore "$id"
cp -p "$case_dir/gitconfig" "$p/.git/config"
cp -p "$p/lua/mini/init.lua" "$case_dir/original"
chmod u+x "$p/lua/mini/init.lua"
expect 4 --restore "$id"
cp -p "$case_dir/original" "$p/lua/mini/init.lua"
touch "$p/Session.vim"
"$GIT_BIN" -C "$p" check-ignore -q Session.vim
expect 4 --restore "$id"
rm "$p/Session.vim"
rm "$source_dir/lazy-lock.json" "$source_dir/lua/azalea/plugin_manifest.lua"
mkdir "$case_dir/recovery"
for tool in sh dash awk find flock sha256sum readlink chmod \
  basename cat cp cut date df dirname env head id ln ls mkdir mktemp mv od paste pwd realpath rm rmdir sort stat tail tee test tr true uniq wc; do
  [ ! -x "/usr/bin/$tool" ] || ln -sf "/usr/bin/$tool" "$case_dir/recovery/"
done
PATH=$case_dir/recovery expect 0 --restore "$id" --nvim /broken --git /broken
[ "$(cat "$config/$odd")" = prior ]
[ "$(cat "$config/notes")" = extra ]
[ "$(
  readlink -n "$plugins/oil.nvim"
  printf .
)" = "$odd." ]
[ "$(readlink "$plugins/devon.nvim")" = ../missing ]
[ "$(cat "$plugins/lazy.nvim")" = file ]
[ "$(cat "$plugins/mini.nvim/old")" = previous ]
[ "$(cat "$XDG_STATE_HOME/$NVIM_APPNAME/undo/history")" = history ]
[ "$(cat "$XDG_CACHE_HOME/$NVIM_APPNAME/test")" = cache ]
expect 4 --restore "$id"
echo 'PASS install, profile, boot and recovery'
. "$root/tests/install_faults.sh"
. "$root/tests/install_locks.sh"
. "$root/tests/install_recovery.sh"
