#!/bin/sh
# Installation needs Neovim and Git. Recovery deliberately depends on neither.
set -eu
export LC_ALL=C
umask 077
tab=$(printf '\t')
header='# format_version=1'
die() {
  printf 'Azalea: %s\n' "$2" >&2
  exit "$1"
}
conflict() {
  printf 'Azalea: %s\n' "$*" >&2
  if [ -n "${id:-}" ]; then
    printf 'Inspect %s and %s. Preserve edits and remove only an inspected empty unmarked directory with rmdir. Retry sh install.sh --restore %s\n' \
      "${dest:-$backup}" "${slot:-$backup}" "$id" >&2
  fi
  exit 4
}
exists() { [ -e "$1" ] || [ -L "$1" ]; }
kind() {
  if [ -L "$1" ]; then
    echo symlink
  elif [ -f "$1" ]; then
    echo file
  elif [ -d "$1" ]; then
    echo dir
  elif [ ! -e "$1" ]; then
    echo absent
  else conflict "Unsupported file: $1"; fi
}
digest() (
  result=$(sha256sum) || exit 1
  printf '%s\n' "${result%% *}"
)

# Use the environment for awk strings, so backslashes are never escape sequences.
encode() {
  value=$1 awk 'BEGIN {
    for(i=1;i<32;i++) code[sprintf("%c",i)]=sprintf("%%%02X",i)
    code["%"]="%25"; code[sprintf("%c",127)]="%7F"
    s=ENVIRON["value"]
    for(i=1;i<=length(s);i++){c=substr(s,i,1); printf "%s",(c in code)?code[c]:c}
  }'
}
decode() {
  decoded=$(value=$1 awk 'BEGIN {
    for(i=1;i<32;i++) code[sprintf("%%%02X",i)]=sprintf("%c",i)
    code["%25"]="%"; code["%7F"]=sprintf("%c",127)
    s=ENVIRON["value"]
    if(s ~ /[[:cntrl:]]/) exit 1
    while(i=index(s,"%")){
      k=substr(s,i,3); if(!(k in code)) exit 1
      printf "%s%s",substr(s,1,i-1),code[k]; s=substr(s,i+3)
    }
    printf "%s.",s
  }') || conflict "Invalid encoded value: $1"
  decoded=${decoded%.}
}
read_link() {
  link=$(readlink -n -- "$1" && printf .) || conflict "Cannot read link $1"
  link=${link%.}
}
canonical() {
  case "/$1/" in */../* | */./*) conflict "Use a path without . or .. components: $1" ;; esac
  physical=$(realpath -m -- "$1" && printf .) || conflict "Cannot resolve $1"
  physical=${physical%??}
  ancestor=$physical
  while ! exists "$ancestor"; do
    ancestor=${ancestor%/*}
    ancestor=${ancestor:-/}
  done
  [ -d "$ancestor" ] && [ ! -L "$ancestor" ] || conflict "Invalid ancestor: $ancestor"
}
check_leaf() {
  canonical "${1%/*}/"
  [ "${physical%/}/${1##*/}" = "$1" ] || conflict "Destination changed: $1"
}
inside() { case "$1/" in "$2/"*) return 0 ;; *) return 1 ;; esac }
disjoint() {
  [ "$1" != / ] && [ "$2" != / ] && ! inside "$1" "$2" && ! inside "$2" "$1" ||
    conflict "Overlapping paths: $1 and $2"
}
# Run twice, including after locking. The final leaf may be a dangling symlink.
placement() {
  set -- "$source" "$backups" "$state" "$cache" "$locks"
  while [ "$#" -gt 0 ]; do
    p=$1
    shift
    canonical "$p"
    [ "$physical" = "$p" ] || conflict "Path changed: $p"
    for other; do disjoint "$p" "$other"; done
    inside "$temp" "$p" && conflict "Unsafe TMPDIR: $temp"
    if [ -n "${work:-}" ]; then disjoint "$work" "$p"; fi
  done
  for p in "$config" "$plugins"; do
    check_leaf "$p"
    inside "$temp" "$p" && conflict "Unsafe TMPDIR: $temp"
    for other in "$source" "$backups" "$state" "$cache" "$locks" ${work:+"$work"}; do
      disjoint "$p" "$other"
    done
  done
  disjoint "$config" "$plugins"
}
parse_paths() {
  for t in manifest.tsv parents.tsv; do
    [ -f "$backup/$t" ] && [ ! -L "$backup/$t" ] || conflict "Invalid $backup/$t"
  done
  # This first parse must not create scratch files, even on a damaged system.
  paths=$(awk -F '\t' -v h="$header" '
    FNR==1 {if($0!=h) exit 1; headers++; next}
    FILENAME==ARGV[1] {
      if(NF!=7 || $1!=++n || seen[$3]++ || $3!~/^\/.+/ || $2!=(n==1?"config":"plugin")) exit 1
      if(n==1) print $3
      else {
        d=$3; if(!sub(/\/[a-zA-Z0-9._-]+$/, "", d) || $3~/\/\.\.?$/) exit 1
        if(n==2) {parent=d;print d} else if(parent!=d) exit 1
      }
      next
    }
    NF!=2 || $1!=++m || seen[$2]++ || $2!~/^\/.+/ {exit 1}
    { print $2 }
    END { if(headers!=2 || (n!=10 && (n<17 || n>29))) exit 1 }
  ' "$backup/manifest.tsv" "$backup/parents.tsv") || conflict "Invalid backup records"
  decode "$(printf '%s\n' "$paths" | head -1)"
  config=$decoded
  decode "$(printf '%s\n' "$paths" | head -2 | tail -1)"
  plugins=$decoded
  while IFS="$tab" read -r num enc; do
    [ "$num" != "$header" ] || continue
    decode "$enc"
    canonical "$decoded"
    [ "$physical" = "$decoded" ] && [ "$decoded" != / ] &&
      { inside "$config" "$decoded" || inside "$plugins" "$decoded"; } || conflict "Invalid parent: $decoded"
    if inside "$temp" "$decoded"; then conflict "Unsafe TMPDIR: $temp"; fi
  done <"$backup/parents.tsv"
}

# All editor processes get disposable XDG roots, including --version and -l.
editor() {
  # AF_UNIX socket names include a process suffix. On deep Linux paths use a
  # short alias for the same private directory, never a shared socket path.
  runtime_dir=$work/run
  if [ "${#runtime_dir}" -gt 68 ]; then runtime_dir=/proc/self/fd/9; fi
  NVIM_LOG_FILE=/dev/null XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" \
    XDG_CONFIG_DIRS="$work/config-dirs" XDG_DATA_DIRS="$work/data-dirs" \
    XDG_STATE_HOME="$work/state" XDG_CACHE_HOME="$work/cache" XDG_RUNTIME_DIR="$runtime_dir" \
    "$nvim" "$@" 9<"$work/run"
}
phase_a() {
  mkdir "$work/run"
  editor --version >"$work/version" &&
    awk 'NR==1 && /^NVIM v[0-9]+\.[0-9]+\./ {split(substr($2,2),v,".");ok=(v[1]+0>0 || v[2]+0>=12)} END {exit !ok}' "$work/version" ||
    die 2 "Need Neovim >= 0.12.0 at $nvim. On older Linux/glibc build Neovim from source."
  "$git" --version >"$work/git.version" || die 2 "Cannot execute Git at $git"
  awk '/^git version / {split($3,v,".");ok=v[1]>2 || (v[1]==2 && v[2]+0>=17)} END{exit !ok}' <"$work/git.version" ||
    die 2 "Need Git >= 2.17 at $git"
  for option in -Pk -Pi; do
    df "$option" "$work" | awk 'END{exit !($4>0)}' || die 2 "Insufficient disk or inodes in $temp"
  done
  sha256sum -- "$source/lazy-lock.json" "$source/lua/azalea/plugin_manifest.lua" >"$work/metadata" ||
    die 3 "Missing metadata in $source"
  cat >"$work/read.lua" <<'LUA'
local src = arg[1]
local manifest = dofile(src .. "/lua/azalea/plugin_manifest.lua")
local lock = vim.json.decode(table.concat(vim.fn.readfile(src .. "/lazy-lock.json"), "\n"))
local seen, repos, features = {}, {}, {}
local core, optional = 0, 0
for _, p in ipairs(manifest) do
  local name = p.name
  assert(name:match("^[%w._-]+$") and name ~= "." and name ~= ".." and not seen[name], "Invalid plugin " .. name)
  seen[name] = true
  assert(p.repo:match("^[%w._-]+/[%w._-]+$") and not p.repo:find("%.%.") and not repos[p.repo], name)
  repos[p.repo] = true
  if p.tier == "core" then
    core = core + 1
  else
    assert(p.tier == "tier2" and p.feature:match("^[a-z_]+$") and not features[p.feature], name)
    features[p.feature], optional = true, optional + 1
  end
  local pin = assert(lock[name], "Missing lock for " .. name)
  assert((p.branch == "main" or p.branch == "master") and pin.branch == p.branch, name)
  assert(pin.commit:match("^[a-f0-9]+$") and #pin.commit == 40, name)
  io.write(name, "\t", p.repo, "\t", pin.commit, "\n")
end
assert(core == 16 and optional == 12, "Expected 16 Core and 12 Tier-2 components")
LUA
  editor --headless -u NONE -i NONE --noplugin -l "$work/read.lua" "$source" >"$work/all-pins" ||
    die 3 "Invalid manifest or lazy-lock.json in $source"
  [ "$(wc -l <"$work/all-pins")" -eq 28 ] || die 3 "Incomplete manifest"
  sha256sum -- "$work/all-pins" >>"$work/metadata" || die 3 "Cannot record manifest"
  sha256sum --status -c "$work/metadata" || die 3 "Source changed while reading pins"
}

# Track canonical identities, including every strict ancestor. Never unlink locks.
lock_paths() {
  lock_path=$(encode "$1")
  printf '%s\tx\n' "$lock_path"
  while [ -n "${lock_path%/*}" ]; do
    lock_path=${lock_path%/*}
    printf '%s\ts\n' "$lock_path"
  done
}
acquire() {
  uid=$(id -u)
  mkdir -m 700 "$locks" 2>/dev/null || :
  [ ! -L "$locks" ] && [ -d "$locks" ] && [ "$(stat -c '%u:%a' "$locks")" = "$(id -u):700" ] ||
    conflict "Unsafe lock storage $locks"
  {
    lock_paths "$config"
    lock_paths "$plugins"
    if [ "$mode" = restore ]; then
      lock_paths "$backup"
      while IFS="$tab" read -r n role path rest; do
        [ "$role" = plugin ] || continue
        decode "$path"
        lock_paths "$decoded"
      done <"$backup/manifest.tsv"
    else
      while read -r name rest; do lock_paths "$plugins/$name"; done <"$work/all-pins"
    fi
  } >"$work/targets"
  awk -F '\t' '{if(a[$1]!="x")a[$1]=$2; if($2=="s")s[$1]=1}
    END{for(i in a) print i "\t" a[i] "\t" (s[i]+0)}' "$work/targets" |
    sort -r >"$work/ordered"
  : >"$work/locks"
  set -- sh "$work/install.sh"
  while IFS="$tab" read -r path level parent; do
    decode "$path"
    key=$locks/$(printf %s "$decoded" | digest)
    for file in "$key.lock" "$key.mut.lock" "$key.parent.lock"; do
      if exists "$file"; then
        [ -f "$file" ] && [ ! -L "$file" ] && [ "$(stat -c '%u:%h' "$file")" = "$uid:1" ] ||
          conflict "Unsafe lock $file"
      fi
    done
    printf '%s\t%s\t%s\n' "$path" "$level" "$key" >>"$work/locks"
    if [ "$mode" = install ] && [ "$parent" = 1 ]; then
      set -- flock -o -s "$key.parent.lock" "$@"
    fi
    set -- flock -n -o -E 5 "-$level" "$key.lock" "$@"
  done <"$work/ordered"
  # Give the locked process the same definitions, without a public lock-bypass option.
  awk '/^# Entry point$/ {exit} {print}' "$self" >"$work/install.sh"
  printf '%s\n' 'locked' >>"$work/install.sh"
  export app config plugins state cache source locks work backups backup mode id git nvim mirrors temp symlink paths
  rc=0
  "$@" || rc=$?
  [ "$rc" != 5 ] || die 5 "Destination busy: $config or $plugins. Retry later."
  exit "$rc"
}
guard_for() {
  target=$1 awk -F '\t' '
    $1==ENVIRON["target"] {print "x", $3; found=1; next}
    index(ENVIRON["target"],$1 "/")==1 {print "s", $3}
    END {exit !found}' "$work/locks" >"$work/guard" || conflict "Unlocked destination $1"
}
mutate() {
  while read -r level key; do
    set -- flock -n -F -E 5 "-$level" "$key.mut.lock" "$@"
  done <"$work/guard"
  "$@"
}
locked() {
  while IFS="$tab" read -r path level key; do
    flock -n -o -E 5 "-$level" "$key.mut.lock" true || die 5 "Busy $path"
  done <"$work/locks"
  for entry in source backups state cache; do
    case "$entry" in
      source)
        wanted=$source
        input=$source_input
        ;;
      backups)
        wanted=$backups
        input=$backup_input
        ;;
      state)
        wanted=$state
        input=$state_input
        ;;
      cache)
        wanted=$cache
        input=$cache_input
        ;;
    esac
    now=$(realpath -m -- "$input" && printf .) || conflict "Cannot resolve $input"
    [ "${now%??}" = "$wanted" ] || conflict "Path changed while acquiring locks: $input"
  done
  if [ "$mode" = restore ]; then
    [ "$(kind "$backup")" = dir ] || conflict "Backup path changed"
    original=$paths
    parse_paths
    [ "$original" = "$paths" ] || conflict "Backup targets changed"
  else
    canonical "$config_input"
    [ "$physical" = "${config%/*}" ] || conflict "Config parent changed"
    canonical "$plugins_input"
    [ "$physical" = "$plugins" ] || conflict "Plugin parent changed"
  fi
  placement
  if [ "$mode" = restore ]; then restore; else install; fi
}
profile=lua/azalea/local.lua
copy_recognized() {
  [ -d "$1" ] && [ ! -L "$1" ] && [ -f "$1/init.lua" ] && [ -f "$1/lua/azalea/plugin_manifest.lua" ]
}
profile_identity() {
  if copy_recognized "$1"; then
    printf 'copy '
    if exists "$1/$profile"; then
      [ -f "$1/$profile" ] || conflict "Invalid profile: $1/$profile"
      digest <"$1/$profile"
    else echo absent; fi
  else echo defaults; fi
}
# Only runtime Lua, the entry point and the immutable lock are shipped.
runtime_copy() (
  set -e
  mkdir -p "$1/lua/azalea" || exit 1
  cd "$source" || exit 1
  cp -p -- init.lua lazy-lock.json "$1/" || exit 1
  find lua/azalea -name '*.lua' ! -name local.lua ! -name '*.local.*' ! -path '*/local/*' \
    ! -path '*.local/*' ! -path '*.local.*/*' -type f -exec cp --parents -p -t "$1" -- {} + || exit 1
  if [ "$symlink" = yes ]; then
    [ ! -L lua ] && [ ! -L lua/azalea ] || exit 1
    for item in lua plugin after autoload colors ftplugin syntax queries ftdetect indent compiler keymap lsp snippets; do
      if exists "$item"; then cp -a -- "$item" "$1/" || exit 1; fi
    done
    for item in init.lua lazy-lock.json; do
      if [ -L "$item" ]; then
        read_link "$item"
        encode "$link" >"$1/.$item.target"
      fi
    done
  fi
)
profile_check() {
  mkdir -p "$work/profile/lua/azalea"
  selected=$config
  if [ "$symlink" = yes ]; then selected=$source; fi
  if copy_recognized "$selected" && exists "$selected/$profile"; then
    [ -f "$selected/$profile" ] || conflict "Invalid profile: $selected/$profile"
    cp -L -- "$selected/$profile" "$work/profile/$profile"
  fi
  cat >"$work/tools.lua" <<'LUA'
vim.opt.rtp:prepend(arg[1])
local config = require("azalea.config")
config.load({ config_root = arg[2] })
-- The installer has locked all candidate destinations before reading the
-- profile. Only selected rows are fetched, inventoried and published.
local pins = vim.fn.readfile(arg[3])
local selected = {}
for i, p in ipairs(require("azalea.plugin_manifest")) do
  assert(pins[i]:match("^[^\t]+") == p.name)
  if require("azalea.lazy").selected(p) then
    selected[#selected + 1] = pins[i]
  end
end
assert(vim.fn.writefile(selected, arg[4]) == 0)
local tools = require("azalea.core.toolchains")
local failures = {}
for _, name in ipairs({ "fzf", "rg", "fd" }) do
  local tool = tools.resolve(name)
  if tool.status ~= "ok" then
    table.insert(failures, tool.error)
  else
    io.write(name, " (", tool.source, ") ", tool.path, "\n")
    if name == "fzf" then
      local version = vim.system({ tool.path, "--version" }, { text = true }):wait(2000)
      if version.code ~= 0 or not tools.fzf_supported(version.stdout) then
        table.insert(failures, "Need fzf >= 0.36.0 at " .. tool.path)
      end
    end
  end
end
for _, tool in ipairs({ tools.cpp(), tools.resolve("clang_format") }) do
  if tool.status == "ok" then
    io.write(tool.name, " (", tool.source, ") ", tool.path, "\n")
  else
    io.write("Optional C/C++ support: ", tool.error, "\n")
  end
end
assert(#failures == 0, table.concat(failures, "\n"))
LUA
  editor --headless -u NONE -i NONE --noplugin -l "$work/tools.lua" "$source" "$work/profile" "$work/all-pins" "$work/pins" ||
    die 2 "Check host toolchains for fzf, rg and fd"
  # The profile may select rows, but cannot change their repositories or SHAs.
  pin_digest=$(digest <"$work/pins") || die 3 "Cannot record plugin selection"
  sha256sum --status -c "$work/metadata" &&
    awk -F '\t' 'NR==FNR {pin[$1]=$0; next} seen[$1]++ || pin[$1]!=$0 {exit 1}' \
      "$work/all-pins" "$work/pins" || die 3 "Plugin selection differs from shipped pins"
  pin_count=$(wc -l <"$work/pins")
  [ "$pin_count" -ge 16 ] && [ "$pin_count" -le 28 ] || die 3 "Invalid plugin selection"
  check_selection 3
  echo "Project overrides apply per project inside Neovim."
}
check_selection() {
  [ "$pin_digest" = "$(digest <"$work/pins")" ] || die "$1" "Staged plugin selection changed"
}
snapshot() {
  sha256sum --status -c "$work/metadata" || die 3 "Manifest or lock changed"
  runtime_copy "$work/runtime" || die 3 "Cannot stage runtime files in $source"
  inventory "$work/runtime" >"$work/source.before" || die 3 "Cannot inspect source"
  if [ "$symlink" = no ]; then
    stat -c '%d:%i' -- "$config" 2>/dev/null >"$work/config.id" || echo absent >"$work/config.id"
    profile_identity "$config" >"$work/copy.before"
  fi
  if [ "$symlink" = yes ]; then
    profile_identity "$source" >"$work/selected"
  else
    cp "$work/copy.before" "$work/selected"
  fi
  profile_check
  if [ -f "$work/profile/$profile" ]; then
    [ "$(cat "$work/selected")" = "copy $(digest <"$work/profile/$profile")" ] || die 3 'Profile changed'
  else
    case "$(cat "$work/selected")" in 'copy absent' | defaults) ;; *) die 3 'Profile disappeared' ;; esac
  fi
}
stable() {
  code=$1
  check_selection "$code"
  rm -rf -- "$work/recheck"
  runtime_copy "$work/recheck" || die "$code" "Cannot read $source"
  inventory "$work/recheck" >"$work/source.now" || die "$code" "Cannot inspect source"
  if ! same "$work/source.before" "$work/source.now" ||
    ! sha256sum --status -c "$work/metadata"; then
    die "$code" "Source changed: $source"
  fi
  if [ "$symlink" = no ]; then
    [ "$(cat "$work/config.id")" = "$(stat -c '%d:%i' -- "$config" 2>/dev/null || echo absent)" ] &&
      [ "$(cat "$work/copy.before")" = "$(profile_identity "$config")" ] ||
      die "$code" "Installed profile changed: $config"
  elif [ "$(profile_identity "$source")" != "$(cat "$work/selected")" ]; then
    die "$code" "Source profile changed: $source"
  fi
}
fetch_pins() {
  stage=$work/data/$app/lazy
  mkdir -p "$stage"
  while read -r name repo sha; do
    url=https://github.com/$repo.git
    from=$url
    if [ -n "$mirrors" ]; then
      from=$mirrors/$name.git
      [ -d "$from" ] || from=$mirrors/$name
      [ -d "$from" ] || die 3 "Missing mirror $from"
    fi
    "$git" clone --quiet --no-checkout --no-hardlinks -- "$from" "$stage/$name" &&
      "$git" -C "$stage/$name" checkout --quiet --detach "$sha" ||
      die 3 "Cannot fetch $name at $sha"
    if [ -n "$mirrors" ]; then
      "$git" -C "$stage/$name" remote set-url origin "$url" || die 3 "Cannot set remote for $name"
    fi
  done <"$work/pins"
}
verify_plugins() {
  check_selection 3
  while read -r name repo sha; do
    got=$("$git" -C "$stage/$name" rev-parse HEAD) || die 3 "Cannot read $name HEAD"
    [ "$got" = "$sha" ] || die 3 "$name expected $sha, got $got"
    # A detached HEAD alone says nothing about the files Neovim will load.
    if [ "$1" = checkout ]; then
      "$git" -C "$stage/$name" diff --quiet --no-ext-diff "$sha" -- &&
        "$git" -C "$stage/$name" ls-files --others >"$work/untracked" &&
        [ ! -s "$work/untracked" ] || die 3 "Dirty checkout of $name at $sha"
      inventory "$stage/$name" plugin >"$work/checkout.$name" || die 3 "Cannot inspect $name"
    else
      matches "$stage/$name" plugin "$work/checkout.$name" || die 3 "Staged plugin changed: $name"
    fi
  done <"$work/pins"
}
verify_stage() {
  stable 3
  if [ "$1" = clean ]; then verify_plugins checkout; else verify_plugins exact; fi
  inventory "$target" >"$work/runtime.before" || die 3 "Cannot inspect staged runtime"
  cat >"$work/verify.lua" <<'LUA'
-- Capture lazy.nvim's scheduled setup errors, including when an optional
-- notification renderer takes over during startup. Profile warnings are OK.
local failure
local notify = vim.notify
local function capture(message, level, opts)
  if level == vim.log.levels.ERROR then
    failure = failure or tostring(message)
  end
  return notify(message, level, opts)
end
vim.notify = capture
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    vim.notify = capture
    vim.schedule(function()
      local ok, err = xpcall(function()
        assert(vim.v.vim_did_enter == 1 and vim.g.azalea_provisioned == true, "Unprovisioned startup")
        if vim.env.AZALEA_PASS == "clean" then
          for _, name in ipairs({ "mini.input", "mini.icons", "mini.statusline", "mini.bufremove", "mini.surround",
              "devon", "catppuccin", "which-key", "flash", "fzf-lua", "oil", "grug-far" }) do
            assert(require(name), name)
          end
          assert(require("azalea.ui").initialized, "Devon failed to initialize")
        end
        require("azalea.lazy").verify(vim.env.AZALEA_PINS, vim.env.AZALEA_PASS)
      end, debug.traceback)
      -- Requiring a module can enqueue an error even when require succeeds.
      vim.schedule(function()
        if not ok or failure or vim.v.errmsg ~= "" then
          io.stderr:write(tostring(err or failure or vim.v.errmsg), "\n")
          vim.cmd("cquit 1")
          return
        end
        local written, result = pcall(vim.fn.writefile, { "ok" }, vim.env.AZALEA_MARKER)
        if not written or result ~= 0 then
          io.stderr:write("Cannot write verification marker: ", tostring(result), "\n")
          vim.cmd("cquit 1")
          return
        end
        vim.cmd("qa!")
      end)
    end)
  end,
})
LUA
  export AZALEA_PINS="$work/pins" AZALEA_VERIFY="$work/verify.lua" AZALEA_PASS="$1" AZALEA_MARKER="$work/$1.ok"
  editor --headless -i NONE --cmd 'lua dofile(vim.env.AZALEA_VERIFY)' >"$work/boot" 2>&1 &&
    [ -f "$AZALEA_MARKER" ] && { [ "$1" = exact ] || [ ! -s "$work/boot" ]; } ||
    {
      cat "$work/boot" >&2
      die 3 "Staged $1 verification failed"
    }
  verify_plugins "$1"
  matches "$target" config "$work/runtime.before" || die 3 "Staged runtime changed during $1 verification"
  echo "Verified $(wc -l <"$work/pins") pinned checkouts ($1 profile)."
}
provision() {
  snapshot
  fetch_pins
  target=$work/config/$app
  mkdir -p "${target%/*}"
  cp -a -- "$work/runtime" "$target"
  rm -f -- "$target/$profile"
  verify_stage clean
  if [ "$symlink" = yes ]; then
    rm -rf -- "$target"
    ln -s -- "$source" "$target"
  elif [ -f "$work/profile/$profile" ]; then
    cp -- "$work/profile/$profile" "$target/$profile"
  fi
  verify_stage exact
  stable 3
}

# Restore cannot call Git. Keep staged paths, modes, blob IDs and flags from
# gitformat-index (SHA-1, versions 2-4), excluding refreshable stat fields,
# cached tree extensions and the file checksum. Cache by exact input bytes
# only within this transaction, which inventories each checkout repeatedly.
index_digest() {
  index_raw=$(digest <.git/index) || return 1
  cached=$work/index.$index_raw
  if [ ! -f "$cached" ]; then
    od -An -v -tu1 .git/index >"$scratch/bytes" || return 1
    awk '
      function byte() {
        if (++field > NF) {
          if ((getline) != 1) exit 1
          field=1
        }
        return $field+0
      }
      function uint(n,    value) {
        while (n--) value=value*256+byte()
        return value
      }
      function skip(n) { while (n--) byte() }
      BEGIN {
        if (uint(4)!=1145655875) exit 1  # DIRC
        version=uint(4); count=uint(4)
        if (version<2 || version>4) exit 1
        for (i=0; i<count; i++) {
          skip(24); mode=uint(4); skip(12)
          blob=""
          for (j=0; j<20; j++) blob=blob sprintf("%02x",byte())
          flags=uint(2); extended=int(flags/16384)%2
          if (extended && version==2) exit 1
          extra=extended ? uint(2) : 0
          if (version==4) {
            # V4 removes N bytes from the previous path, then adds a suffix.
            b=byte(); n=b%128
            while (b>=128) { b=byte(); n=(n+1)*128+b%128 }
            if (2*n>length(path)) exit 1
            path=substr(path,1,length(path)-2*n)
          } else path=""
          while ((b=byte())!=0) path=path sprintf("%02x",b)
          size=length(path)/2
          if (!size || flags%4096!=(size<4095 ? size : 4095)) exit 1
          if (version<4) skip((8-(63+2*extended+size)%8)%8)
          print path,mode,blob,flags,extra
        }
      }' "$scratch/bytes" >"$scratch/staged" || return 1
    digest <"$scratch/staged" >"$cached" || return 1
  fi
  read -r index_sha <"$cached"
}

# Digest files in batches. Keep raw names and symlink targets NUL-delimited
# until the final TSV encoding, including the last newline in a target.
inventory() (
  exists "$1" || exit 0
  scratch=$(mktemp -d "$work/inventory.XXXXXXXX") || exit 1
  trap 'rm -rf "$scratch"' EXIT
  mode_inv=${2:-}
  ref_snapshot=${3:-}
  receipt=${4:-}
  index_raw= index_sha=
  base=$1
  if [ "$mode_inv" = plugin ] || [ "$mode_inv" = plugin-partial ]; then
    [ -d "$base" ] && [ ! -L "$base" ] && cd -P "$base" || exit 1
    base=.
    if exists .git/index; then
      [ -f .git/index ] && [ ! -L .git/index ] && index_digest || exit 1
    elif [ "$mode_inv" = plugin ]; then
      exit 1
    fi
    set -- ! -path './.git/objects/*'
  else
    set --
  fi
  find "$base" -fprintf "$scratch/stat" '%y%m\0%P\0%l\0%D:%i\0' "$@" -type f \
    -exec sha256sum -z -- {} + >"$scratch/hashes" || exit 1
  base="$base" refs="$scratch/refs" receipt="$receipt" index_raw="$index_raw" index_sha="$index_sha" awk -v plugin="$mode_inv" '
    function encode(s,   i,c,r) {
      if(s !~ /[[:cntrl:]%]/) return s
      for(i=1;i<=length(s);i++) {
        c=substr(s,i,1); r=r ((c in code)?code[c]:c)
      }
      return r
    }
    function valid(name) {
      return name ~ /^refs\/.+/ && name!="refs/stash" && name !~ /[[:cntrl:] ~^:?*\[\\]|\.\.|@\{|\/\.|\/\/|[.\/]$|\.lock(\/|$)/
    }
    function sha(s) { return length(s)==40 && s ~ /^[a-f0-9]+$/ }
    # Ignore changes to Git object storage, never arbitrary user files there.
    function object_entry(path,kind,   name) {
      if(kind=="d") return (path==".git/objects" || path ~ /^\.git\/objects\/(pack|info|info\/commit-graphs|[0-9a-f][0-9a-f])$/)
      if(kind!="f") return 0
      name=substr(path,14)
      if(name ~ /^[0-9a-f][0-9a-f]\/[0-9a-f]+$/) return length(name)==41
      if(name ~ /^pack\/pack-[0-9a-f]+\.(pack|idx|rev|bitmap|mtimes|promisor)$/) {
        sub(/^pack\/pack-/,"",name); sub(/\..*/,"",name)
        return sha(name)
      }
      if(name ~ /^info\/commit-graphs\/graph-[0-9a-f]+\.graph$/) {
        sub(/^.*graph-/,"",name); sub(/\.graph$/,"",name)
        return sha(name)
      }
      return (name ~ /^info\/(packs|commit-graph|commit-graphs\/commit-graph-chain)$/ || name=="pack/multi-pack-index")
    }
    function read_git(path,   row,extra) {
      RS="\n"
      if((getline row < path)!=1 || (getline extra < path)!=0) exit 1
      close(path); RS="\0"
      return row
    }
    BEGIN {
      if(ENVIRON["receipt"]!="") {
        while((rc=getline row < ENVIRON["receipt"])>0) {
          if(split(row,r," ")!=2 || r[1]!~/^[0-9]+:[0-9]+$/ || r[2]!~/^[0-7]?[0145][0-7][0-7]$/) exit 1
          original[r[1]]=r[2]
        }
        if(rc<0) exit 1
        close(ENVIRON["receipt"])
      }
      RS="\0"; OFS="\t"; base=ENVIRON["base"]
      for(i=1;i<32;i++) code[sprintf("%c",i)]=sprintf("%%%02X",i)
      code["%"]="%25"; code[sprintf("%c",127)]="%7F"
    }
    FILENAME==ARGV[1] {
      file=substr($0,67)
      digest[file==base?".":substr(file,length(base)+2)]=substr($0,1,64)
      next
    }
    {
      kind=substr($0,1,1); mode="mode=" substr($0,2)
      if((getline path)!=1 || (getline target)!=1 || (getline identity)!=1) exit 1
      # Only undo the recorded u+w adjustment on that same directory.
      if(kind=="d" && identity in original) {
        if(mode=="mode=" (original[identity]+200)) mode="mode=" original[identity]
        else if(mode!="mode=" original[identity]) exit 1
      }
      if(path=="") path="."
      if(plugin ~ /^plugin/ && path ~ /^\.git\/objects(\/|$)/) {
        if(!object_entry(path,kind)) exit 1
        next
      }
      if(kind=="f" && !(path in digest)) exit 1
      if(plugin ~ /^plugin/ && path ~ /^\.git(\/|$)/) {
        if(path==".git" || path==".git/refs") {
          if(kind!="d") exit 1
          if(path==".git/refs") { refs=1; next }
          gitdir=1
        }
        if(path==".git/index") {
          if(kind!="f" || digest[path]!=ENVIRON["index_raw"]) exit 1
          # A refresh recreates the index under the current umask.
          print path,"git_index",ENVIRON["index_sha"]; next
        }
        if(path==".git/HEAD") {
          if(kind!="f") exit 1
          head=read_git(path)
          if(!sha(head)) exit 1
          print path,"git_head",head; next
        }
        if(path==".git/config") {
          if(kind!="f") exit 1
          RS="\n"
          while((rc=getline row < path)>0)
            if(tolower(row) ~ /^[[:space:]]*refstorage[[:space:]]*=/ && tolower(row) !~ /=[[:space:]]*files[[:space:]]*$/) exit 1
          if(rc<0) exit 1
          close(path); RS="\0"; config=1
          print path,"git_config",digest[path]; next
        }
        # repack runs update-server-info. Only a well-formed advertisement
        # is disposable. The actual loose and packed refs are checked below.
        if(path==".git/info/refs") {
          if(kind!="f") exit 1
          RS="\n"
          while((rc=getline row < path)>0) {
            if(split(row,a,/\t/)!=2 || !sha(a[1])) exit 1
            sub(/\^\{\}$/,"",a[2])
            if(!valid(a[2])) exit 1
          }
          if(rc<0) exit 1
          close(path); RS="\0"; next
        }
        if(path==".git/packed-refs") {
          if(kind!="f") exit 1
          RS="\n"
          while((rc=getline row < path)>0) {
            if(row ~ /^#/) continue
            if(row ~ /^\^/ && sha(substr(row,2))) continue
            if(split(row,a,/ /)!=2 || !sha(a[1]) || !valid(a[2]) || a[2] in packed) exit 1
            packed[a[2]]=a[1]
          }
          if(rc<0) exit 1
          close(path); RS="\0"; next
        }
        if(path ~ /^\.git\/refs\//) {
          if(kind=="d") next
          ref=substr(path,6)
          if(kind!="f" || !valid(ref)) exit 1
          value=read_git(path)
          if(!sha(value) && !(value ~ /^ref: / && valid(substr(value,6)))) exit 1
          loose[ref]=value; next
        }
      }
      if(kind=="d") print encode(path),"dir",mode
      else if(kind=="l") print encode(path),"symlink",encode(target)
      else if(kind=="f") print encode(path),"file","sha256=" digest[path] ";" mode
      else exit 1
    }
    END {
      if(plugin=="plugin" && (!gitdir || !refs || !config || !head)) exit 1
      if(plugin ~ /^plugin/ && (refs || ".git/packed-refs" in digest)) {
        printf "%s","" > ENVIRON["refs"]
        for(ref in loose) packed[ref]=loose[ref]
        for(ref in packed) print ref,packed[ref] > ENVIRON["refs"]
      }
    }' "$scratch/hashes" "$scratch/stat" >"$scratch/tree" || exit 1
  if [ -f "$scratch/refs" ]; then
    sort "$scratch/refs" >"$scratch/ordered" || exit 1
    ordered=$scratch/ordered
    if [ "$mode_inv" = plugin-partial ] && exists "$backup/refs"; then
      # Cleanup may already have unlinked packed-refs or some loose refs.
      # Check survivors against the stream bound to published.tsv's digest.
      [ -d "$backup/refs" ] && [ ! -L "$backup/refs" ] || exit 1
      ordered=$backup/refs/$order
      [ -f "$ordered" ] && [ ! -L "$ordered" ] || exit 1
      awk 'FILENAME==ARGV[1]{known[$0]=1; next} !($0 in known){exit 1}' \
        "$ordered" "$scratch/ordered" || exit 1
    elif [ -n "$ref_snapshot" ]; then
      cp -- "$ordered" "$ref_snapshot" || exit 1
    fi
    sum=$(sha256sum <"$ordered") || exit 1
    printf '.git/refs\tgit_refs\t%s\n' "${sum%% *}" >>"$scratch/tree"
  fi
  sort "$scratch/tree"
)

atomic_status() {
  printf '%s\n' "$1" >"$backup/.status-$$"
  mv -T -- "$backup/.status-$$" "$backup/status"
}
same() (
  first=$(digest <"$1") && second=$(digest <"$2") && [ "$first" = "$second" ]
)
record() {
  order=$1 role=$2 dest=$3 replacement=$4 archive=$5
  encoded=$(encode "$dest")
  prior=$(kind "$dest")
  raw="" expected=-
  inventory "$dest" >"$work/before.$order" || conflict "Cannot inventory $dest"
  case "$prior" in
    file | dir)
      cp -a -- "$dest" "$backup/archive/$archive" || conflict "Cannot archive $dest"
      expected=$(digest <"$work/before.$order")
      ;;
    symlink)
      read_link "$dest"
      raw=$(encode "$link")
      archive=
      ;;
    absent) archive= ;;
  esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$order" "$role" "$encoded" "$prior" "$raw" "$archive" "$expected" >>"$backup/manifest.tsv"
  if [ "$role" = plugin ]; then published=git_checkout; else published=$(kind "$replacement"); fi
  inventory "$replacement" "$role" "$backup/refs/$order" >"$work/pub.$order" || conflict "Invalid staged files at $replacement"
  if [ "$role" = config ]; then
    same "$work/runtime.before" "$work/pub.$order" || conflict "Staged config changed: $replacement"
  else
    got=$(awk -F '\t' '$2=="git_head"{print $3}' "$work/pub.$order")
    [ "$got" = "$6" ] || conflict "$replacement expected $6, got $got"
    same "$work/checkout.${replacement##*/}" "$work/pub.$order" || conflict "Staged plugin changed: $replacement"
  fi
  path="$encoded" awk -v role="$role" -v k="$published" 'BEGIN{OFS="\t"}{print role,ENVIRON["path"],k,$0}' \
    "$work/pub.$order" >>"$backup/published.tsv"
}
archive_check() {
  case "$prior" in
    file | dir)
      [ "$(kind "$backup/archive/$archive")" = "$prior" ] || conflict "Archive kind mismatch: $archive"
      inventory "$backup/archive/$archive" >"$work/prior.$order" || conflict "Cannot read archive $archive"
      [ "$(digest <"$work/prior.$order")" = "$expected" ] || conflict "Corrupt archive: $archive"
      ;;
    symlink) printf '.\tsymlink\t%s\n' "$raw" >"$work/prior.$order" ;;
    absent) : >"$work/prior.$order" ;;
  esac
}
rows() {
  awk -F '\t' 'BEGIN{OFS=FS} NR>1{if($5=="")$5="-";if($6=="")$6="-";print}' "$backup/manifest.tsv"
}
load_row() {
  decode "$encoded"
  dest=$decoded
  check_leaf "$dest"
  guard_for "$encoded"
  slot=
}
# A replacement recorded early can change while the remaining rows are
# archived. Check the complete set before both readiness and publication.
check_replacements() {
  stable 4
  # The manifest has one header and one configuration row before the plugins.
  [ "$(wc -l <"$backup/manifest.tsv")" -eq "$((pin_count + 2))" ] || conflict "Incomplete backup manifest"
  matches "$target" config "$work/runtime.before" || conflict "Staged config changed: $target"
  while read -r name repo sha; do
    matches "$stage/$name" plugin "$work/checkout.$name" || conflict "Staged plugin changed: $name"
  done <"$work/pins"
}
archived_profile_matches() {
  # The archive inventory already authenticates link text. A relative link
  # can resolve to an unrelated location under archive/config. Only the live
  # path in stable() can verify its referent against the staged profile.
  selected=$(cat "$work/copy.before") || return 1
  [ "$selected" != defaults ] || return 0
  awk -F '\t' -v profile="$profile" -v selected="$selected" '
    $2=="symlink" && ($1=="lua" || $1=="lua/azalea" || $1==profile) {linked=1}
    $1==profile && $2=="file" {digest=substr($3,8,64)}
    END {exit !(linked || selected=="copy " (digest==""?"absent":digest))}
  ' "$work/prior.1"
}
backup_create() {
  stamp=$(date -u +%Y%m%dT%H%M%SZ)
  mkdir -p "$backups"
  seq=1
  while exists "$backups/$stamp-$$-$seq"; do seq=$((seq + 1)); done
  id=$stamp-$$-$seq
  backup=$backups/$id
  mkdir -m 700 -- "$backup"
  atomic_status creating
  mkdir -p "$backup/archive/lazy" "$backup/created" "$backup/refs"
  for t in manifest parents published swap; do printf '%s\n' "$header" >"$backup/$t.tsv"; done
  record 1 config "$config" "$target" config
  n=1
  while read -r name repo sha; do
    n=$((n + 1))
    record "$n" plugin "$plugins/$name" "$stage/$name" "lazy/$name" "$sha"
  done <"$work/pins"

  awk -F '\t' 'NR>1 {p=$3;while(sub(/\/[^/]+$/, "",p) && p!="") {
    if(!seen[p]++){d=gsub("/","/",p);print d "\t" p}
  }}' "$backup/manifest.tsv" | sort -n >"$work/parents"
  n=0
  while IFS="$tab" read -r _ path; do
    decode "$path"
    if ! exists "$decoded"; then
      n=$((n + 1))
      printf '%s\t%s\n' "$n" "$path" >>"$backup/parents.tsv"
    fi
  done <"$work/parents"
  (cd "$backup" && sha256sum manifest.tsv parents.tsv published.tsv >checksums.sha256 &&
    sha256sum -c --status checksums.sha256) || conflict "Backup checksum failure"
  rows >"$work/rows"
  while IFS="$tab" read -r order role encoded prior raw archive expected; do
    load_row
    archive_check
    same "$work/prior.$order" "$work/before.$order" || conflict "Archive changed: $dest"
  done <"$work/rows"
  if [ "$symlink" = no ]; then
    archived_profile_matches || conflict "Archived local.lua differs from staged profile"
  elif copy_recognized "$config" && exists "$config/$profile"; then
    echo "Archived prior copy's local.lua in $backup. Linked mode now uses the source profile."
  fi
  check_replacements
  atomic_status ready
  trap 'rc=$?; if [ "$rc" != 0 ]; then echo "Check $backup and retry sh install.sh --restore $id" >&2; fi' EXIT
}
parent_guard() {
  if inside "$config" "$decoded"; then
    guard_for "$(encode "$config")"
  else guard_for "$(encode "$plugins")"; fi
}
create_parents() {
  while IFS="$tab" read -r num path; do
    [ "$num" != "$header" ] || continue
    decode "$path"
    parent_guard
    check_leaf "$decoded"
    if mutate mkdir -- "$decoded" 2>/dev/null; then
      stat -c '%d:%i' -- "$decoded" >"$backup/created/.$num"
      mv -T "$backup/created/.$num" "$backup/created/$num"
    else
      [ "$(kind "$decoded")" = dir ] || conflict "Failed to create $decoded"
    fi
  done <"$backup/parents.tsv"
}
# Atomic replacement keeps a complete history, even across interrupted renames.
journal() {
  phase=$1
  next_log=$(mktemp "$backup/.swap.XXXXXXXX")
  cat "$backup/swap.tsv" >"$next_log"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$order" "$encoded" "$enc_slot" "$op" "$nonce" "$phase" >>"$next_log"
  mv -T -- "$next_log" "$backup/swap.tsv"
}
marker() {
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$order" "$encoded" "$op" "$nonce" >"$work/marker"
}
reserve() {
  op=$1
  nonce=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
  [ -n "$nonce" ] || conflict 'Cannot reserve a swap'
  slot=${dest%/*}/.azalea-swap-$id-$order-$nonce
  enc_slot=$(encode "$slot")
  if exists "$slot"; then conflict "Occupied swap $slot"; fi
  journal reserving
  if ! mutate mkdir -m 700 -- "$slot"; then
    journal aborted
    conflict "Cannot reserve $slot"
  fi
  marker
  mutate cp -- "$work/marker" "$slot/.azalea-slot"
  journal acquired
}
check_slot() {
  [ -d "$slot" ] && [ ! -L "$slot" ] && [ -f "$slot/.azalea-slot" ] && [ ! -L "$slot/.azalea-slot" ] ||
    conflict "Unconfirmed swap $slot"
  marker
  same "$work/marker" "$slot/.azalea-slot" || conflict "Incorrect marker in $slot"
  unknown=$(find "$slot" -mindepth 1 -maxdepth 1 ! -name .azalea-slot ! -name old ! -name new ! -name restore -print)
  [ -z "$unknown" ] || conflict "Unexpected swap entries: $unknown"
}
# Only change directories in private swap payloads. Never follow links.
make_dirs_writable() {
  mutate find "$1" -type d ! -perm -200 -exec chmod u+w -- {} +
}
teardown() {
  check_slot
  if exists "$slot/old" && { exists "$slot/new" || exists "$slot/restore"; }; then
    conflict "Unexpected replacement in $slot"
  fi
  [ "$phase" = cleanup ] || journal cleanup
  receipt="$backup/.cleanup-$nonce"
  for child in old new restore; do
    exists "$slot/$child" || continue
    if [ -d "$slot/$child" ] && [ ! -L "$slot/$child" ]; then
      # Record original modes before chmod, so an interrupted removal can
      # still validate surviving old entries against their exact inventory.
      if [ "$child" = old ] && ! exists "$receipt"; then
        find "$slot/old" -type d ! -perm -200 -printf '%D:%i %m\n' >"$work/readonly" || conflict "Cannot inspect $slot/old"
        if [ -s "$work/readonly" ]; then
          next_modes=$(mktemp "$backup/.modes.XXXXXXXX")
          cat "$work/readonly" >"$next_modes"
          mv -T -- "$next_modes" "$receipt"
        fi
      fi
      make_dirs_writable "$slot/$child" || conflict "Cannot prepare $slot/$child for removal"
    fi
    mutate rm -rf -- "$slot/$child" || conflict "Cannot clean $slot/$child"
  done
  if exists "$receipt"; then rm -f -- "$receipt"; fi
  mutate rm -f -- "$slot/.azalea-slot"
  mutate rmdir -- "$slot"
  journal "done"
}
matches() {
  inventory "$1" "$2" >"$work/live" || return 1
  same "$work/live" "$3"
}
rename_entry() {
  ! exists "$2" && mutate mv -nT -- "$1" "$2" && ! exists "$1"
}
replace() {
  if ! rename_entry "$1" "$dest"; then
    if ! exists "$dest" && exists "$slot/old"; then
      rename_entry "$slot/old" "$dest" || conflict "Rollback interrupted at $slot"
    fi
    conflict "Failed rename to $dest"
  fi
}
install() {
  provision
  backup_create
  check_replacements
  create_parents
  while IFS="$tab" read -r order role encoded prior raw archive expected; do
    load_row
    if [ "$role" = config ]; then replacement=$target; else replacement=$stage/${dest##*/}; fi
    reserve install
    journal staging
    mutate cp -a -- "$replacement" "$slot/new"
    matches "$slot/new" "$role" "$work/pub.$order" || conflict "Staging conflict at $slot"
    matches "$dest" prior "$work/prior.$order" || conflict "Destination changed: $dest"
    journal swapping
    if exists "$dest"; then rename_entry "$dest" "$slot/old" || conflict "Cannot move $dest"; fi
    matches "$slot/old" prior "$work/prior.$order" || conflict "Changed original in $slot/old"
    replace "$slot/new"
    matches "$dest" "$role" "$work/pub.$order" || conflict "Changed replacement at $dest"
    matches "$slot/old" prior "$work/prior.$order" || conflict "Changed original in $slot/old"
    teardown
  done <"$work/rows"
  echo "Installed $config. Restore with sh install.sh --restore $id"
}

# Validate immutable records before using a relative path from the backup.
validate_backup() {
  for t in status checksums.sha256 manifest.tsv published.tsv parents.tsv swap.tsv; do
    [ -f "$backup/$t" ] && [ ! -L "$backup/$t" ] || conflict "Invalid $t"
  done
  for t in archive archive/lazy created; do
    [ -d "$backup/$t" ] && [ ! -L "$backup/$t" ] || conflict "Invalid $t"
  done
  case "$(cat "$backup/status")" in ready | restoring) ;; *) conflict "Invalid backup status" ;; esac
  (cd "$backup" && sha256sum manifest.tsv parents.tsv published.tsv) >"$work/checksums"
  same "$work/checksums" "$backup/checksums.sha256" || conflict "Backup checksum mismatch"
  work="$work" awk -F '\t' -v h="$header" '
    FNR==1 {if($0!=h) exit 1; next}
    FILENAME==ARGV[1] {
      expected++; order[$3]=$1; role[$3]=$2; name=$3; sub(/^.*\//,"",name)
      if($4=="symlink" || $4=="absent") {
        if(($4=="symlink")!=($5!="") || $6!="" || $7!="-") exit 1
      } else if(($4!="dir" && $4!="file") || $5!="" || $6!=($2=="config"?"config":"lazy/" name) ||
        length($7)!=64 || $7!~/^[0-9a-f]+$/) exit 1
      next
    }
    {
      if(NF!=6 || !($2 in order) || role[$2]!=$1 || ($1=="plugin"?$3!="git_checkout":$3!~/^(symlink|dir)$/) ||
        seen[$2,$4]++ || $4=="" || $4 ~ /^\// || ($4!="." && ("/" $4 "/") ~ /\/(\.\.?|)\//) ||
        $5!~/^(dir|file|symlink|git_head|git_refs|git_config|git_index)$/ || $6=="") exit 1
      if($5=="git_index" && ($1!="plugin" || $4!=".git/index" || length($6)!=64 || $6!~/^[a-f0-9]+$/)) exit 1
      if($4==".") {roots++; if($5!=($3=="symlink"?"symlink":"dir")) exit 1}
      print $4 FS $5 FS $6 > (ENVIRON["work"] "/pub." order[$2])
    }
    END{if(roots!=expected) exit 1}' "$backup/manifest.tsv" "$backup/published.tsv" ||
    conflict "Invalid inventory"
  rows >"$work/rows"
  while IFS="$tab" read -r order role encoded prior raw archive expected; do
    load_row
    if [ "$prior" = symlink ]; then decode "$raw"; fi
    archive_check
  done <"$work/rows"
}
validate_swaps() {
  awk -F '\t' -v h="$header" -v id="$id" '
    FILENAME==ARGV[1] {if(FNR>1) dest[$1]=$3;next}
    FNR==1 {if($0!=h)exit 1;got=1;next}
    {
      d=$1;w=$3;op=$4;n=$5;phase=$6
      parent=$2;sub(/\/[^/]+$/,"",parent)
      if(NF!=6 || !(d in dest) || dest[d]!=$2 || op!~/^(install|restore)$/ || n!~/^[a-zA-Z0-9]+$/ ||
         w!=parent "/.azalea-swap-" id "-" d "-" n) exit 1
      prev=last[w]
      if(phase=="reserving") {
        if(prev || active[d] || nonce[n]++) exit 1
        active[d]=w; owner[w]=op; indexof[w]=d
      } else if(active[d]!=w || owner[w]!=op ||
        !((prev=="reserving" && phase~/^(aborted|acquired|cleanup)$/) ||
          (prev=="acquired" && phase~/^(staging|swapping|cleanup)$/) ||
          (prev=="staging" && phase~/^(swapping|cleanup)$/) ||
          (prev=="swapping" && phase=="cleanup") || (prev=="cleanup" && phase=="done"))) exit 1
      if(phase=="done" || phase=="aborted") delete active[d]
      last[w]=phase;row[w]=$0
    }
    END{if(!got) exit 1;for(w in last) print row[w]}' "$backup/manifest.tsv" "$backup/swap.tsv" >"$work/history" ||
    conflict "Invalid swap journal"
  while IFS="$tab" read -r order encoded enc_slot op nonce phase; do
    decode "$enc_slot"
    slot=$decoded
    if [ "$op" = install ]; then : >"$work/reserved.$order"; fi
    case "$phase" in
      aborted | done) if exists "$slot"; then conflict "Unexpected terminal swap $slot"; fi ;;
      *) printf '%s\t%s\t%s\t%s\n' "$enc_slot" "$op" "$nonce" "$phase" >"$work/active.$order" ;;
    esac
  done <"$work/history"
}
# Require each expected row. On cleanup only a subset may remain. Keep extra
# rows separate, so a config merge cannot overwrite a different prior entry.
difference() {
  awk -F '\t' -v partial="$3" '
    FILENAME==ARGV[1] {want[$1]=$0; next}
    $1 in want {if(want[$1]!=$0) exit 1; delete want[$1];next}
    {print}
    END{if(!partial) for(i in want)exit 1}' "$1" "$2" >"$work/extra"
}
merged() {
  awk -F '\t' '
    FILENAME==ARGV[1] {prior[$1]=$0;kind[$1]=$2;next}
    FILENAME==ARGV[2] {pub[$1]=$0;next}
    {
      if($1 in prior && prior[$1]!=$0)exit 1
      add[$1]=$0
      p=$1
      while(sub(/\/[^/]+$/,"",p)){
        if(p in prior){if(kind[p]!="dir")exit 1}
        else if(p in pub)add[p]=pub[p]
      }
    }
    END{for(i in prior)print prior[i];for(i in add)if(!(i in prior))print add[i]}' \
    "$work/prior.$order" "$work/pub.$order" "$work/extra" >"$work/union" || conflict "Conflicting addition at $dest"
  sort "$work/union" >"$work/merged"
}
published_tree() {
  inv_mode=$role
  if [ "$role" = plugin ] && [ "$2" = 1 ]; then inv_mode=plugin-partial; fi
  inventory "$1" "$inv_mode" "" "${3:-}" >"$work/present" || conflict "Cannot inventory $1"
  difference "$work/pub.$order" "$work/present" "$2" || conflict "Changed published entry at $1"
  if [ "$role" = plugin ] && [ -s "$work/extra" ] &&
    awk -F '\t' '$2=="git_index"{found=1} END{exit !found}' "$work/extra"; then
    conflict "Backup $id is missing Git index baseline for $1. Preserve the checkout and inspect staged changes before manual recovery."
  fi
  if [ -s "$work/extra" ] && [ "$role/$prior" != config/dir ]; then conflict "Unexpected additions at $1"; fi
  merged
}
restored_tree() {
  inventory "$1" prior >"$work/restored" || return 1
  if same "$work/prior.$order" "$work/restored"; then return 0; fi
  [ "$role/$prior" = config/dir ] &&
    difference "$work/prior.$order" "$work/restored" 0 &&
    awk -F '\t' '
      FILENAME==ARGV[1]{pub[$1]=$0;next}
      $1 in pub {
        if($2!="dir" || pub[$1]!=$0)exit 1
        shared[$1]=1;next
      }
      {p=$1;while(sub(/\/[^/]+$/,"",p))needed[p]=1}
      END{for(p in shared)if(!(p in needed))exit 1}' \
      "$work/pub.$order" "$work/extra"
}
# Compare again after moving D, with both trees intact.
verify_pair() {
  published_tree "$slot/old" 0
  matches "$1" prior "$work/merged" || conflict "Restored content differs from archive plus additions: $1"
}
stage_restore() {
  case "$prior" in
    absent) return 0 ;;
    symlink)
      decode "$raw"
      mutate ln -s -- "$decoded" "$slot/restore"
      ;;
    file | dir)
      mutate cp -a -- "$backup/archive/$archive" "$slot/restore"
      if [ -s "$work/extra" ]; then
        difference "$work/prior.$order" "$work/merged" 0 || conflict "Invalid merge"
        make_dirs_writable "$slot/restore" || conflict "Cannot prepare $slot/restore for additions"
        while IFS="$tab" read -r path type value; do
          decode "$path"
          if [ "$type" = dir ]; then
            mutate mkdir -m 700 -- "$slot/restore/$decoded"
          else
            mutate cp -aT -- "$dest/$decoded" "$slot/restore/$decoded"
          fi
        done <"$work/extra"
        # Populate children first, then apply exact modes from leaves to root.
        awk -F '\t' '$2=="dir" && (FILENAME==ARGV[1] || $3~/[0145][0-7][0-7]$/)' \
          "$work/extra" "$work/prior.$order" >"$work/changed-dirs"
        sort -r "$work/changed-dirs" >"$work/modes"
        while IFS="$tab" read -r path type value; do
          decode "$path"
          mutate chmod "00${value#mode=}" -- "$slot/restore/$decoded"
        done <"$work/modes"
      fi
      ;;
  esac
  matches "$slot/restore" prior "$work/merged" || conflict "Invalid restoration at $slot"
}
restore_one() {
  published_tree "$dest" 0
  reserve restore
  if [ "$prior" != absent ]; then
    journal staging
    stage_restore
  fi
  journal swapping
  rename_entry "$dest" "$slot/old" || conflict "Cannot move $dest"
  verify_pair "$slot/restore"
  if [ "$prior" != absent ]; then replace "$slot/restore"; fi
  verify_pair "$dest"
  teardown
}
cleanup_check() {
  receipt=
  if exists "$backup/.cleanup-$nonce"; then
    receipt="$backup/.cleanup-$nonce"
    [ -f "$receipt" ] && [ ! -L "$receipt" ] || conflict "Invalid cleanup record $receipt"
  fi
  if exists "$slot/new" || exists "$slot/restore"; then
    if exists "$slot/old"; then conflict "Unexpected replacement in $slot"; fi
    if [ "$op" = install ]; then
      matches "$dest" prior "$work/prior.$order" || conflict "Cannot discard $slot/new"
      action=skip
    else
      published_tree "$dest" 0
      action=restore
    fi
    return
  fi
  if [ "$op" = install ]; then
    if exists "$slot/old"; then
      inventory "$slot/old" prior "" "$receipt" >"$work/surviving" &&
        difference "$work/prior.$order" "$work/surviving" 1 && [ ! -s "$work/extra" ] ||
        conflict "Changed residual payload $slot/old"
      published_tree "$dest" 0
      action=restore
    fi
  elif exists "$slot/old"; then
    published_tree "$slot/old" 1 "$receipt"
    restored_tree "$dest" && difference "$work/merged" "$work/restored" 0 ||
      conflict "Changed residual payload $slot/old"
    action=skip
  fi
}
# The dry run classifies every target before status or any journal is advanced.
# Re-run the same classifier immediately before acting on each target.
classify() {
  action=classify
  finish=none
  if [ -f "$work/active.$order" ]; then
    IFS="$tab" read -r enc_slot op nonce phase <"$work/active.$order"
    decode "$enc_slot"
    slot=$decoded
    if ! exists "$slot"; then
      case "$phase" in
        reserving) finish=aborted ;;
        cleanup) finish="done" ;;
        *) conflict "Missing swap $slot" ;;
      esac
    else
      check_slot
      finish=teardown
      if [ "$op" = install ]; then other=restore; else other=new; fi
      if exists "$slot/$other"; then conflict "Unexpected $other in $slot"; fi
      case "$phase" in
        cleanup) cleanup_check ;;
        reserving | acquired | staging)
          if exists "$slot/old"; then conflict "Premature old payload $slot"; fi
          if [ "$op" = install ]; then
            matches "$dest" prior "$work/prior.$order" || conflict "Changed original $dest"
            action=skip
          else
            published_tree "$dest" 0
            action=restore
          fi
          ;;
        swapping)
          if [ "$op" = install ]; then
            if ! exists "$dest" && exists "$slot/old"; then
              matches "$slot/old" prior "$work/prior.$order" || conflict "Cannot roll back $slot"
              finish=rollback
              action=skip
            elif exists "$slot/new"; then
              ! exists "$slot/old" && matches "$dest" prior "$work/prior.$order" ||
                conflict "Changed original $dest"
              action=skip
            else
              matches "$slot/old" prior "$work/prior.$order" || conflict "Changed original in $slot"
              published_tree "$dest" 0
              action=restore
            fi
          elif ! exists "$slot/old"; then
            published_tree "$dest" 0
            action=restore
          else
            if exists "$dest"; then
              ! exists "$slot/restore" || conflict "Ambiguous recovery in $slot"
              verify_pair "$dest"
            else
              verify_pair "$slot/restore"
              if [ "$prior" != absent ]; then finish=forward; fi
            fi
            action=skip
          fi
          ;;
      esac
    fi
  fi
  if [ "$action" = classify ]; then
    if [ ! -f "$work/reserved.$order" ]; then
      matches "$dest" prior "$work/prior.$order" || conflict "Unexpected change before publication: $dest"
      action=skip
    elif restored_tree "$dest"; then
      action=skip
    else
      published_tree "$dest" 0
      action=restore
    fi
  fi
}
prune() {
  sort -nr "$backup/parents.tsv" >"$work/reverse-parents"
  while IFS="$tab" read -r num path; do
    [ "$num" != "$header" ] || continue
    receipt=$backup/created/$num
    [ -f "$receipt" ] && [ ! -L "$receipt" ] || continue
    decode "$path"
    parent_guard
    lock=$locks/$(printf %s "$decoded" | digest).parent.lock
    mutate flock -n -F "$lock" sh -c '
      [ -d "$1" ] && [ ! -L "$1" ] && [ "$(stat -c "%d:%i" -- "$1")" = "$(cat "$2")" ] &&
        rmdir -- "$1" 2>/dev/null' sh "$decoded" "$receipt" || :
  done <"$work/reverse-parents"
}
restore() {
  validate_backup
  validate_swaps
  sort -nr "$work/rows" >"$work/reverse"
  for pass in preflight execute; do
    if [ "$pass" = execute ]; then atomic_status restoring; fi
    while IFS="$tab" read -r order role encoded prior raw archive expected; do
      load_row
      classify
      [ "$pass" = execute ] || continue
      case "$finish" in
        aborted | done) journal "$finish" ;;
        teardown) teardown ;;
        rollback)
          rename_entry "$slot/old" "$dest" || conflict "Cannot roll back $dest"
          teardown
          ;;
        forward)
          replace "$slot/restore"
          verify_pair "$dest"
          teardown
          ;;
      esac
      if [ "$action" = restore ]; then restore_one; fi
    done <"$work/reverse"
  done
  prune
  atomic_status restored
  echo "Restored $id"
}

# Entry point
self=$(realpath -- "$0")
source=${self%/*}
nvim=${NVIM_BIN:-nvim}
git=${GIT_BIN:-git}
mirrors=${AZALEA_PLUGIN_CACHE:-}
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
backups=${AZALEA_BACKUP_ROOT:-$state_home/azalea-backups}
mode="" symlink=no id="" paths="" backup="" work=""
usage() {
  die 1 'Usage: sh install.sh (--check | --install | --restore ID) [--symlink] [--source DIR] [--backup-root DIR] [--plugin-cache DIR] [--nvim PATH] [--git PATH]'
}
while [ "$#" -gt 0 ]; do
  case "$1" in
    --install | --check | --restore)
      [ -z "$mode" ] || usage
      mode=${1#--}
      if [ "$mode" = restore ]; then
        shift
        id=${1:-}
        [ -n "$id" ] || usage
      fi
      ;;
    --symlink) symlink=yes ;;
    --nvim | --git | --source | --backup-root | --plugin-cache)
      [ -n "${2:-}" ] || usage
      case "$1" in
        --nvim) nvim=$2 ;; --git) git=$2 ;; --source) source=$2 ;;
        --backup-root) backups=$2 ;; --plugin-cache) mirrors=$2 ;;
      esac
      shift
      ;;
    *) usage ;;
  esac
  shift
done
[ -n "$mode" ] || usage
command -v flock >/dev/null || die 2 'Install util-linux flock'
unset CDPATH NVIM VIM VIMRUNTIME VIMINIT EXINIT LUA_PATH LUA_CPATH LUA_INIT
app=${NVIM_APPNAME:-nvim}
case "$app" in /* | . | .. | */../* | ../* | */.. | */./* | */. | */ | *//*) conflict "Invalid application name" ;; esac
export source_input="$source" backup_input="$backups" state_input="$state_home/$app" cache_input="${XDG_CACHE_HOME:-$HOME/.cache}/$app"
source=$(realpath -m -- "$source" && printf .) || conflict "Invalid source"
source=${source%??}
canonical "$backups"
backups=$physical
canonical "$state_home/$app"
state=$physical
canonical "${XDG_CACHE_HOME:-$HOME/.cache}/$app"
cache=$physical
canonical "${TMPDIR:-/tmp}"
temp=$physical
locks=/tmp/azalea-locks-uid-$(id -u)
if [ "$mode" = restore ]; then
  [ "$symlink" = no ] || usage
  printf '%s\n' "$id" | awk 'NR!=1 || !/^[0-9]+T[0-9]+Z-[0-9]+-[0-9]+$/ || substr($0,9,1)!="T" || substr($0,16,1)!="Z" {exit 1}' ||
    conflict "Invalid backup ID"
  backup=$backups/$id
  [ -d "$backup" ] && [ ! -L "$backup" ] || conflict "Missing backup $backup"
  parse_paths
else
  config=${XDG_CONFIG_HOME:-$HOME/.config}/$app
  export config_input="${config%/*}" plugins_input="${XDG_DATA_HOME:-$HOME/.local/share}/$app/lazy"
  canonical "$config_input"
  config=$physical/${app##*/}
  canonical "$plugins_input"
  plugins=$physical
fi
placement
work=$(mktemp -d "$temp/azalea-work.XXXXXXXX") || die 2 "Check TMPDIR permissions and free space: $temp"
trap 'rm -rf -- "$work"' EXIT
placement
export TMPDIR="$work"
if [ "$mode" != restore ]; then
  phase_a
  if [ "$mode" = check ]; then
    profile_check
    echo "Azalea prerequisites passed."
    exit 0
  fi
fi
acquire
