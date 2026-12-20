#!/bin/sh
# A read-only parent still permits preserving its children through a swap.
(
  fresh
  trap 'find "$case_dir" -type d ! -perm -200 -exec chmod u+w -- {} +' EXIT
  mkdir -p "$config/lua" "$case_dir/outside" "$case_dir/wrappers"
  echo previous >"$config/lua/original"
  chmod 0555 "$config/lua" "$case_dir/outside"
  install_ok
  mkdir -p "$config/lua/my notes/private"
  echo keep >"$config/lua/my notes/private/memo"
  ln -s "$case_dir/outside" "$config/lua/my notes/link"
  chmod 0550 "$config/lua/my notes" "$config/lua/my notes/private"

  # Interrupt after making the verified old payload removable. A changed
  # remnant must still block retry, even with a recorded permission change.
  real_rm=$(command -v rm)
  export real_rm
  cat >"$case_dir/wrappers/rm" <<'SH'
#!/bin/sh
for arg do
  case "$arg" in "$XDG_CONFIG_HOME"/.azalea-swap-*/old) exit 1 ;; esac
done
exec "$real_rm" "$@"
SH
  chmod +x "$case_dir/wrappers/rm"
  PATH="$case_dir/wrappers:$PATH" expect 4 --restore "$id"
  slot=$(tail -n 1 "$backup/swap.tsv" | cut -f3)
  residual="$slot/old/lua/my notes/private"
  [ "$(stat -c %a "$residual")" = 750 ] || fail "cleanup did not prepare read-only remnants"
  chmod 0755 "$residual"
  expect 4 --restore "$id"
  chmod 0750 "$residual"
  echo changed >"$residual/memo"
  expect 4 --restore "$id"
  echo keep >"$residual/memo"
  expect 0 --restore "$id"
  [ ! -e "$slot" ] || fail "restore left a swap payload"
  [ "$(cat "$config/lua/original")" = previous ]
  [ "$(cat "$config/lua/my notes/private/memo")" = keep ]
  [ "$(readlink "$config/lua/my notes/link")" = "$case_dir/outside" ]
  for dir in "$config/lua" "$case_dir/outside" "$backup/archive/config/lua"; do
    [ "$(stat -c %a "$dir")" = 555 ] || fail "changed mode of $dir"
  done
  for dir in "$config/lua/my notes" "$config/lua/my notes/private"; do
    [ "$(stat -c %a "$dir")" = 550 ] || fail "lost mode of $dir"
  done
)

# Sourced by install_spec.sh. Snapshot a real install once, then reconstruct
# crash points on its disposable destinations without rerunning provisioning.
(
  fresh
  mkdir -p "$config" "$plugins"
  printf 'prior\n' >"$config/original"
  printf 'prior file\n' >"$plugins/flash.nvim"
  link_text=$(printf '../missing\tlink\n_')
  link_text=${link_text%_}
  ln -s "$link_text" "$plugins/devon.nvim"
  install_ok
  history=$backup/swap.tsv
  saved=$case_dir/published
  mkdir "$saved"
  mv "$config" "$saved/config"
  for name in flash.nvim devon.nvim which-key.nvim; do
    mv "$plugins/$name" "$saved/$name"
  done
  rm -rf "$plugins"
  mkdir "$plugins"
  printf 'prior file\n' >"$plugins/flash.nvim"
  ln -s "$link_text" "$plugins/devon.nvim"
  prior="$backup/archive/$(awk -F '\t' '$2=="config" { print $6 }' "$backup/manifest.tsv")"
  awk -F '\t' 'NR==1 || $1==1' "$history" >"$saved/config-installed"
  [ "$(tail -n 1 "$saved/config-installed" | cut -f6)" = done ] || fail "missing completed install swap"

  # Config was published first. Untouched plugin destinations must still
  # match the archive, even if the first install swap never completed.
  reset_case() {
    rm -rf "$config"
    cp "$saved/config-installed" "$history"
    printf 'ready\n' >"$backup/status"
    if [ "$1" = install ]; then
      head -n 1 "$saved/config-installed" >"$history"
      cp -a "$prior" "$config"
    else
      cp -a "$saved/config" "$config"
      printf 'keep\n' >"$config/note"
      printf 'restoring\n' >"$backup/status"
    fi
  }
  phase() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$order" "$dest" "$slot" "$op" "$nonce" "$1" >>"$history"
  }
  reserve() {
    op=$1
    dest=$2
    order=$(awk -F '\t' -v d="$dest" '$3==d {print $1}' "$backup/manifest.tsv")
    [ -n "$order" ] || fail "no record for $dest"
    nonce=test${order}${op}
    slot=${dest%/*}/.azalea-swap-$id-$order-$nonce
    phase reserving
  }
  mark_slot() {
    mkdir -m 700 "$slot"
    printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$order" "$dest" "$op" "$nonce" >"$slot/.azalea-slot"
  }
  begin_swap() {
    reserve "$1" "$2"
    mark_slot
    phase acquired
    phase staging
  }
  recover() {
    expect 0 --restore "$id"
    [ "$(cat "$backup/status")" = restored ] || fail "unfinished restore"
    [ "$(cat "$config/original")" = prior ] && [ ! -e "$config/init.lua" ] || fail "wrong restored config"
    [ ! -e "$slot" ] && [ ! -L "$slot" ] || fail "swap survived cleanup"
    awk -F '\t' 'NR>1 { phase[$3]=$6 } END {
      for (w in phase) if (phase[w]!="done" && phase[w]!="aborted") exit 1
    }' "$history" || fail "reservation left open"
  }
  conflict() {
    cp "$history" "$saved/preflight"
    before=$(cat "$backup/status")
    expect 4 --restore "$id"
    cmp "$history" "$saved/preflight" && [ "$(cat "$backup/status")" = "$before" ] ||
      fail "preflight changed journal/status"
    grep -Fq "$id" "$case_dir/out" && grep -Fq "$slot" "$case_dir/out" ||
      fail "missing backup ID or swap path in recovery instructions"
  }
  note_kept() {
    [ "$(cat "$config/note")" = keep ] || fail "lost compatible config addition"
  }

  # After the first rename the only required rollback payload is old.
  reset_case install
  begin_swap install "$config"
  phase swapping
  mv "$config" "$slot/old"
  recover

  # A published-only directory may survive only as an unchanged parent
  # of an accepted addition in a restored config.
  reset_case install
  cp "$saved/config-installed" "$history"
  mkdir -p "$config/lua/azalea"
  chmod --reference="$saved/config/lua" "$config/lua"
  chmod --reference="$saved/config/lua/azalea" "$config/lua/azalea"
  expect 4 --restore "$id"
  echo keep >"$config/lua/azalea/personal.lua"
  chmod u-w "$config/lua/azalea"
  expect 4 --restore "$id"
  chmod --reference="$saved/config/lua/azalea" "$config/lua/azalea"
  expect 0 --restore "$id"
  [ "$(cat "$config/lua/azalea/personal.lua")" = keep ] || fail "changed restored addition"

  for operation in install restore; do
    reset_case "$operation"
    reserve "$operation" "$config"
    recover
    awk -F '\t' -v w="$slot" '$3==w { last=$6 } END { exit last!="aborted" }' "$history" ||
      fail "unused reservation not aborted"

    reset_case "$operation"
    reserve "$operation" "$config"
    mkdir "$slot"
    conflict
    [ -d "$slot" ] && grep -Fq rmdir "$case_dir/out" || fail "markerless directory needs manual inspection"
    echo private >"$slot/unrelated"
    conflict
    [ "$(cat "$slot/unrelated")" = private ] || fail "markerless content changed"
    rm "$slot/unrelated"
    rmdir "$slot"
    mark_slot
    cp "$slot/.azalea-slot" "$saved/marker"
    echo invalid >"$slot/.azalea-slot"
    conflict
    rm "$slot/.azalea-slot"
    ln -s "$saved/marker" "$slot/.azalea-slot"
    conflict
    rm "$slot/.azalea-slot"
    mv "$saved/marker" "$slot/.azalea-slot"
    touch "$slot/unexpected"
    conflict
    rm "$slot/unexpected"
    mv "$slot" "$saved/elsewhere"
    ln -s "$saved/elsewhere" "$slot"
    conflict
    rm "$slot"
    mv "$saved/elsewhere" "$slot"
    recover # marker written just before phase=acquired

    reset_case "$operation"
    reserve "$operation" "$config"
    mark_slot
    phase acquired
    recover

    reset_case "$operation"
    begin_swap "$operation" "$config"
    if [ "$operation" = install ]; then stage=new; else stage=restore; fi
    mkdir "$slot/$stage"
    touch "$slot/$stage/incomplete"
    recover

    for point in before between after cleanup removed; do
      reset_case "$operation"
      begin_swap "$operation" "$config"
      if [ "$operation" = install ]; then
        cp -a "$saved/config" "$slot/new"
      else
        cp -a "$prior" "$slot/restore"
        cp -a "$config/note" "$slot/restore/"
      fi
      phase swapping
      if [ "$point" != before ]; then
        mv "$config" "$slot/old"
        if [ "$point" != between ]; then mv "$slot/$stage" "$config"; fi
        if [ "$point" = cleanup ] || [ "$point" = removed ]; then
          phase cleanup
          if [ "$operation" = install ]; then rm "$slot/old/original"; else rm "$slot/old/init.lua"; fi
        fi
        if [ "$point" = removed ]; then
          rm -rf "$slot/old"
          rm "$slot/.azalea-slot"
          conflict # marker gone, rmdir had not run
          rmdir "$slot"
        else
          if [ "$operation" = install ]; then changed=original; else changed=init.lua; fi
          if [ -f "$slot/old/$changed" ]; then cp -a "$slot/old/$changed" "$saved/content"; fi
          echo external >"$slot/old/$changed"
          conflict
          [ "$(cat "$slot/old/$changed")" = external ] || fail "overwrote changed old payload"
          rm "$slot/old/$changed"
          if [ -f "$saved/content" ]; then mv "$saved/content" "$slot/old/$changed"; fi
          if [ "$operation" = restore ]; then
            echo changed >"$slot/old/note"
            conflict
            echo keep >"$slot/old/note"
          fi
        fi
      fi
      recover
      if [ "$operation" = restore ]; then note_kept; fi
    done
  done

  # A second rename that fails must roll back immediately. A failed slot
  # mkdir must record aborted without adopting the directory that beat it.
  mkdir "$saved/bin"
  cat >"$saved/bin/mv" <<'MV'
#!/bin/sh
for arg do
  case "$arg" in */.azalea-swap-*/restore) exit 1 ;; esac
done
exec "$real_mv" "$@"
MV
  cat >"$saved/bin/mkdir" <<'MKDIR'
#!/bin/sh
for arg do
  case "$arg" in
    */.azalea-swap-*)
      "$real_mkdir" "$arg" && echo private >"$arg/other"
      exit 1 ;;
  esac
done
exec "$real_mkdir" "$@"
MKDIR
  real_mv=$(command -v mv)
  real_mkdir=$(command -v mkdir)
  export real_mv real_mkdir
  for fault in mkdir mv; do
    reset_case restore
    chmod +x "$saved/bin/$fault"
    (
      PATH="$saved/bin:$PATH"
      export PATH
      expect 4 --restore "$id"
    )
    chmod -x "$saved/bin/$fault"
    [ -f "$config/init.lua" ] && note_kept || fail "published config missing after $fault failure"
    slot=$(tail -n 1 "$history" | cut -f3)
    if [ "$fault" = mkdir ]; then
      [ "$(tail -n 1 "$history" | cut -f6)" = aborted ] || fail "mkdir failure did not abort"
      [ "$(cat "$slot/other")" = private ] || fail "foreign directory affected"
      rm "$slot/other"
      rmdir "$slot"
    fi
    recover
    note_kept
  done

  # Replay the remaining prior kinds at the cut after the first rename.
  # A previously absent checkout must use removal only.
  for name in flash.nvim devon.nvim which-key.nvim; do
    reset_case restore
    reserve install "$plugins/$name"
    for p in acquired staging swapping cleanup done; do phase "$p"; done
    begin_swap restore "$plugins/$name"
    if [ "$name" != which-key.nvim ]; then mv "$dest" "$slot/restore"; fi
    phase swapping
    mv "$saved/$name" "$slot/old"
    if [ "$name" = which-key.nvim ]; then
      touch "$slot/old/changed"
      conflict
      rm "$slot/old/changed"
      phase cleanup
      "$GIT_BIN" -C "$slot/old" pack-refs --all
      test -s "$slot/old/.git/packed-refs" || fail "no packed refs to remove"
      rm "$slot/old/.git/packed-refs"
      mkdir -p "$slot/old/.git/refs/heads"
      cp "$slot/old/.git/HEAD" "$slot/old/.git/refs/heads/unexpected"
      conflict
      rm "$slot/old/.git/refs/heads/unexpected"
    fi
    recover
    note_kept
  done
  [ "$(cat "$plugins/flash.nvim")" = "prior file" ] || fail "missing prior file"
  [ "$(
    readlink -n "$plugins/devon.nvim"
    printf _
  )" = "${link_text}_" ] || fail "changed raw symlink"
  [ ! -e "$plugins/which-key.nvim" ] && [ ! -L "$plugins/which-key.nvim" ] || fail "expected removal only"
  [ -z "$(find "$plugins" -name '.azalea-swap-*' -print)" ] || fail "unfinished plugin swap"
)
