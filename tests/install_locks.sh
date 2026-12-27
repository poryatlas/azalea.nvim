#!/bin/sh
# Sourced by install_spec.sh under network isolation. Pause real children, never
# the supervising flock processes, so lock lifetime can be tested independently.
lock_dir=/tmp/azalea-locks-uid-$(id -u)
lock_file() {
  hash=$(printf %s "$1" | sha256sum)
  printf '%s/%s%s.lock\n' "$lock_dir" "${hash%% *}" "$2"
}

pause_install() {
  gate="$case_dir/gate"
  mkdir "$gate"
  cat >"$gate/git" <<'WRAPPER'
#!/bin/sh
set -eu
case "${0##*/}" in
  git) real=$real_git ;;
  mv) real=$real_mv ;;
esac
case "$pause_at:$*" in
  clone:*clone*|publish:*/.azalea-swap-*/new" $AZALEA_TEST_MV_TARGET")
    # Walk past any helper subshells up to the innermost flock -o child.
    p=$PPID
    while [ "$p" -gt 1 ]; do
      next=$(awk '/^PPid:/{print $2}' "/proc/$p/status")
      if [ "$(cat "/proc/$next/comm")" = flock ]; then
        printf '%s\n' "$p" >"$gate/shell"
        break
      fi
      p=$next
    done
    n=0
    while [ ! -e "$gate/release" ]; do
      n=$((n+1))
      [ "$n" -lt 2400 ] && [ -d "$gate" ] || exit 1
      sleep .05
    done
    [ "$pause_at" != clone ] || exit 0
    ;;
esac
exec "$real" "$@"
WRAPPER
  chmod +x "$gate/git"
  ln -s git "$gate/mv"
  real_mv=$(command -v mv)
  real_git=$(command -v "${GIT_BIN:-git}")
  real_mv="$real_mv" real_git="$real_git" pause_at="$1" AZALEA_TEST_MV_TARGET="$config" gate="$gate" \
    PATH="$gate:$PATH" GIT_BIN="$gate/git" dash "$root/install.sh" --source "$source_dir" \
    --install --git "$gate/git" >"$gate/log" 2>&1 &
  supervisor=$!
  attempts=0
  until [ -s "$gate/shell" ]; do
    attempts=$((attempts + 1))
    if [ "$attempts" -gt 1200 ] || ! kill -0 "$supervisor" 2>/dev/null; then
      cat "$gate/log" >&2
      fail "failed to pause $1"
    fi
    sleep .05
  done
}

kill_installer() {
  victim=$(cat "$gate/shell")
  grep -aq 'install.sh' "/proc/$victim/cmdline" || fail "unexpected lock owner"
  kill -KILL "$victim"
  if wait "$supervisor"; then fail "installer survived SIGKILL"; fi
  flock -n "$(lock_file "$config" '')" true || fail "outer lock leaked into orphan"
}

busy_lock() {
  if flock -n -E 5 "$1" true; then fail "expected contention on $1"; else
    [ "$?" -eq 5 ] || fail "invalid lock $1"
  fi
}

fresh
pause_install clone
[ "$(stat -c '%u:%a' "$lock_dir")" = "$(id -u):700" ] && [ ! -L "$lock_dir" ] || fail "unsafe lock directory"
busy_lock "$(lock_file "$config" '')"
busy_lock "$(lock_file "$plugins" '')"
for name in lazy.nvim mini.nvim devon.nvim which-key.nvim catppuccin flash.nvim fzf-lua oil.nvim grug-far.nvim blink.cmp vim-fugitive mason.nvim; do
  busy_lock "$(lock_file "$plugins/$name" '')"
done
expect 5 --install
(
  # Different state, TMPDIR, and data roots cannot hide the config overlap.
  export XDG_DATA_HOME="$case_dir/peer" XDG_STATE_HOME="$case_dir/peer-state" TMPDIR="$case_dir"
  expect 5 --install
  export XDG_CONFIG_HOME="$config/nested"
  expect 5 --install
  export XDG_CONFIG_HOME="$plugins" NVIM_APPNAME=oil.nvim
  expect 5 --install
)
[ ! -e "$config" ] && [ ! -e "$plugins" ] && [ ! -e "$backup_root" ] || fail "busy install wrote live data"
(
  # While the first install depends on missing shared ancestors, a sibling
  # may create them but its restore must skip their now-contended pruning.
  export NVIM_APPNAME=azalea-sibling
  config="$XDG_CONFIG_HOME/$NVIM_APPNAME"
  plugins="$XDG_DATA_HOME/$NVIM_APPNAME/lazy"
  install_ok
  [ -s "$backup/created/1" ] || fail "missing successful mkdir receipt"
  expect 0 --restore "$id"
  [ -d "$XDG_CONFIG_HOME" ] && [ -d "$XDG_DATA_HOME" ] || fail "pruned busy parent"
  [ ! -e "$config" ] && [ ! -e "$plugins" ] || fail "sibling restore incomplete"
)
kill_installer
[ ! -e "$config" ] && [ ! -e "$plugins" ] || fail "private staging mutated live paths"
: >"$gate/release"

fresh
pause_install publish
set -- "$backup_root"/*/manifest.tsv
backup=${1%/manifest.tsv}
id=${backup##*/}
kill_installer
mut=$(lock_file "$config" .mut)
busy_lock "$mut"
expect 5 --install
expect 5 --restore "$id"
[ "$(cat "$backup/status")" = ready ] && [ ! -e "$config" ] || fail "busy guard allowed publication"
: >"$gate/release"
flock -w 10 "$mut" true || fail "orphan did not release its mutation lock"
[ -f "$config/init.lua" ] || fail "orphan rename failed"
# Simulate a crash before writing one receipt and replace another parent.
order=$(awk -F '\t' -v dir="$XDG_CONFIG_HOME" '$2 == dir {print $1}' "$backup/parents.tsv")
rm "$backup/created/$order"
mv "$plugins" "$plugins.original"
mkdir "$plugins"
expect 0 --restore "$id"
[ -d "$XDG_CONFIG_HOME" ] && [ -d "$plugins" ] || fail "pruned unconfirmed or replaced parent"
[ ! -e "$config" ] || fail "failed to recover interrupted publication"
