#!/bin/sh
# Sourced by install_spec.sh. Fail before publication, even with an existing copy.
fault_case() {
  fresh
  mkdir -p "$config/lua/azalea"
  cp "$source_dir/lua/azalea/plugin_manifest.lua" "$config/lua/azalea/"
  echo '-- installed copy' >"$config/init.lua"
  echo 'return {}' >"$config/lua/azalea/local.lua"
  cp -a "$config" "$case_dir/prior"
}

fault_expect() {
  cp "$source_dir/lazy-lock.json" "$case_dir/lock"
  expect "$@"
  cmp "$case_dir/lock" "$source_dir/lazy-lock.json" || fail "shipped lock changed"
  test ! -L "$config" && diff -r "$case_dir/prior" "$config" || fail "live config changed"
  test ! -e "$plugins" || fail "published plugins after a fault"
  if [ "$1" = 4 ]; then
    test "$(cat "$backup_root"/*/status)" = creating || fail "archive drift marked ready"
  elif [ -d "$backup_root" ]; then
    test -z "$(ls -A "$backup_root")" || fail "backup before staging succeeded"
  fi
}

fault_case
fault_expect 2 --install --nvim "$case_dir/missing"
grep -Ei 'source|build' "$case_dir/out" >/dev/null || fail "missing Linux build guidance"
fault_case
printf '%s\n' '#!/bin/sh' 'echo "NVIM v0.11.6"' >"$case_dir/old"
chmod +x "$case_dir/old"
fault_expect 2 --check --nvim "$case_dir/old"
fault_case
printf '%s\n' '#!/bin/sh' 'echo "git version 2.16.6"' >"$case_dir/old"
chmod +x "$case_dir/old"
fault_expect 2 --install --git "$case_dir/old"
printf '#!/bin/sh\necho "git version 2.50.0"\nexit 9\n' >"$case_dir/old"
fault_expect 2 --check --git "$case_dir/old"

fault_case
sed -i '/"flash\.nvim":/d' "$source_dir/lazy-lock.json"
fault_expect 3 --install
fault_case
sed -i '/"flash\.nvim":/s/[0-9a-f]\{40\}/bad-pin/' "$source_dir/lazy-lock.json"
fault_expect 3 --install

# Fail a real local fetch without touching any shared mirror.
fault_case
mkdir "$case_dir/empty"
fault_expect 3 --install --plugin-cache "$case_dir/empty"

# Use two real commits. The older one can load, the pinned one cannot.
fault_case
fault_repo=$tmp/flash
fault_cache=$tmp/cache-fault
mkdir -p "$fault_repo/lua/flash" "$fault_cache"
for mirror in "$AZALEA_PLUGIN_CACHE"/*.git; do
  [ "${mirror##*/}" = flash.nvim.git ] || ln -s "$mirror" "$fault_cache/"
done
export fault_real_git="$(command -v "${GIT_BIN:-git}")"
fault_git() { "$fault_real_git" -C "$fault_repo" -c user.name=Fixture -c user.email=fixture@example.invalid "$@"; }
fault_git init -q
fault_git symbolic-ref HEAD refs/heads/main
echo 'return {}' >"$fault_repo/lua/flash/init.lua"
fault_git add lua
fault_git commit -qm working
fault_before=$(fault_git rev-parse HEAD)
cat >"$fault_repo/lua/flash/init.lua" <<'LUA'
vim.fn.writefile({ "loaded" }, vim.env.AZALEA_FAULT_MARK)
error("flash.nvim: injected failure")
LUA
fault_git commit -qam unloadable
fault_pin=$(fault_git rev-parse HEAD)
fault_git clone -q --bare . "$fault_cache/flash.nvim.git"
sed -i "/\"flash\\.nvim\":/s/[0-9a-f]\\{40\\}/$fault_pin/" "$source_dir/lazy-lock.json"
export AZALEA_FAULT_MARK="$case_dir/loaded"
fault_expect 3 --install --plugin-cache "$fault_cache"
test -f "$AZALEA_FAULT_MARK" || fail "on-demand flash.nvim was never exercised"
grep -F flash "$case_dir/out" >/dev/null || fail "no failing component named"

# Replace only the requested checkout SHA, leaving rev-parse fully functional.
fault_case
sed -i "/\"flash\\.nvim\":/s/[0-9a-f]\\{40\\}/$fault_pin/" "$source_dir/lazy-lock.json"
export fault_pin fault_before
cat >"$case_dir/git-wrapper" <<'SH'
#!/bin/sh
case " $* " in
    *" checkout "*)
        for arg do
            shift
            if [ "$arg" = "$fault_pin" ]; then arg=$fault_before; fi
            set -- "$@" "$arg"
        done ;;
esac
exec "$fault_real_git" "$@"
SH
chmod +x "$case_dir/git-wrapper"
fault_expect 3 --install --plugin-cache "$fault_cache" --git "$case_dir/git-wrapper"
for sha in "$fault_before" "$fault_pin"; do
  grep -F "$sha" "$case_dir/out" >/dev/null || fail "missing SHA in mismatch diagnostic"
done

# A profile can select a subset, never a replacement commit. A marker write
# error must also exit instead of leaving the headless editor running.
for drift in selection marker; do
  fault_case
  export drift fault_nvim="$NVIM_BIN" AZALEA_FAULT_MARK="$case_dir/drift"
  cat >"$case_dir/nvim" <<'SH'
#!/bin/sh
set -eu
if [ "$drift" = marker ] && [ "${AZALEA_PASS:-}" = exact ]; then
    mkdir "$AZALEA_MARKER"
    touch "$AZALEA_FAULT_MARK"
    exec timeout -k 2 30 "$fault_nvim" "$@"
fi
"$fault_nvim" "$@"
if [ "$drift" = selection ]; then
    for arg do
        case "$arg" in
            */tools.lua)
                sed -i "1s/[0-9a-f]\{40\}/$fault_pin/" "$TMPDIR/pins"
                touch "$AZALEA_FAULT_MARK" ;;
        esac
    done
fi
SH
  chmod +x "$case_dir/nvim"
  fault_expect 3 --install --nvim "$case_dir/nvim"
  test -f "$AZALEA_FAULT_MARK" || fail "missed $drift failure"
  case "$drift" in
    selection) grep -F 'differs from shipped pins' "$case_dir/out" >/dev/null || fail 'accepted changed selection' ;;
    marker) grep -F 'Cannot write verification marker' "$case_dir/out" >/dev/null || fail 'unhandled marker failure' ;;
  esac
done

# A successful VimEnter is not permission to publish a changed stage.
for drift in lock head plugin pins; do
  fault_case
  export drift fault_nvim="$NVIM_BIN" AZALEA_FAULT_MARK="$case_dir/drift"
  cat >"$case_dir/nvim" <<'SH'
#!/bin/sh
"$fault_nvim" "$@" || exit $?
if [ "${AZALEA_PASS:-}" = exact ] && [ -f "$AZALEA_MARKER" ]; then
    case "$drift" in
        lock) echo >>"$XDG_CONFIG_HOME/$NVIM_APPNAME/lazy-lock.json" ;;
        pins) sed -i '$d' "$AZALEA_PINS" ;;
        head) printf '%040d\n' 1 >"$XDG_DATA_HOME/$NVIM_APPNAME/lazy/flash.nvim/.git/HEAD" ;;
        plugin) echo 'error("same HEAD")' >"$XDG_DATA_HOME/$NVIM_APPNAME/lazy/flash.nvim/lua/flash/init.lua" ;;
    esac
    touch "$AZALEA_FAULT_MARK"
fi
SH
  chmod +x "$case_dir/nvim"
  fault_expect 3 --install --nvim "$case_dir/nvim"
  test -f "$AZALEA_FAULT_MARK" || fail "missed staged $drift change"
done
unset drift

# Mutate each replacement before its own record and again while saving
# the final plugin's refs, after both earlier records have been written.
for drift in config plugin late-config late-plugin late-pins; do
  fault_case
  fault_cp=$(command -v cp)
  export fault_cp AZALEA_FAULT_MARK="$case_dir/drift"
  mkdir "$case_dir/wrappers"
  cat >"$case_dir/wrappers/cp" <<'SH'
#!/bin/sh
for arg do
    case "$drift:$arg" in
        config:*/archive/config|plugin:*/archive/config|late-*:*/refs/17)
            case "${drift#late-}" in
                config) echo >>"${AZALEA_MARKER%/*}/config/$NVIM_APPNAME/lazy-lock.json" ;;
                plugin) echo >>"${AZALEA_MARKER%/*}/data/$NVIM_APPNAME/lazy/flash.nvim/lua/flash/init.lua" ;;
                pins) sed -i '$d' "$AZALEA_PINS" ;;
            esac
            touch "$AZALEA_FAULT_MARK" ;;
    esac
done
exec "$fault_cp" "$@"
SH
  chmod +x "$case_dir/wrappers/cp"
  export drift
  PATH="$case_dir/wrappers:$PATH" fault_expect 4 --install
  test -f "$AZALEA_FAULT_MARK" || fail "missed archive-time $drift change"
done
unset drift

# Synchronize with the first staged VimEnter or the actual config archive copy.
# At each boundary only the mode-specific profile is modified by the fixture.
for fault_mode in copy --symlink; do
  for boundary in verified archive; do
    fault_case
    fault_profile=$config/lua/azalea/local.lua
    if [ "$fault_mode" = --symlink ]; then
      fault_profile=$source_dir/lua/azalea/local.lua
      echo 'return {}' >"$fault_profile"
    else
      echo 'return { icon_style = "glyph" }' >"$case_dir/prior/lua/azalea/local.lua"
    fi
    export fault_profile AZALEA_FAULT_MARK="$case_dir/verified"
    mkdir "$case_dir/wrappers"
    if [ "$boundary" = verified ]; then
      cat >>"$source_dir/init.lua" <<'LUA'

vim.api.nvim_create_autocmd("VimEnter", {
  callback = function() vim.fn.writefile({ "entered" }, vim.env.AZALEA_FAULT_MARK) end,
})
LUA
      export fault_nvim="$NVIM_BIN"
      cat >"$case_dir/wrappers/nvim" <<'SH'
#!/bin/sh
"$fault_nvim" "$@" || exit $?
if [ -f "$AZALEA_FAULT_MARK" ]; then
    echo 'return { icon_style = "glyph" }' >"$fault_profile"
fi
SH
      chmod +x "$case_dir/wrappers/nvim"
      fault_expect 3 --install --nvim "$case_dir/wrappers/nvim" ${fault_mode#copy}
    else
      export fault_cp="$(command -v cp)"
      cat >"$case_dir/wrappers/cp" <<'SH'
#!/bin/sh
for arg do
    case "$arg" in
        */archive/config) echo 'return { icon_style = "glyph" }' >"$fault_profile" ;;
    esac
done
exec "$fault_cp" "$@"
SH
      chmod +x "$case_dir/wrappers/cp"
      PATH="$case_dir/wrappers:$PATH" fault_expect 4 --install ${fault_mode#copy}
    fi
    grep -q glyph "$fault_profile" || fail "$fault_mode drift injection missed $boundary"
  done
done
unset AZALEA_FAULT_MARK fault_profile fault_cp fault_nvim fault_real_git fault_pin fault_before
