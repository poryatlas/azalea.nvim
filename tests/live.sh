#!/bin/sh
# Exercise actual compilers, servers and formatting. All plugin inputs stay local.
set -eu
: "${AZALEA_PLUGIN_CACHE:?Prepare locked plugin mirrors first}"
export NVIM_BIN="${NVIM_BIN:-nvim}"
export AZALEA_ROOT="$(CDPATH='' cd -P -- "$(dirname -- "$0")/.." && pwd)"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/azalea-live.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
# Compare the same physical project paths that the LSP clients use.
tmp=$(realpath -- "$tmp")
unset VIMINIT EXINIT VIM VIMRUNTIME NVIM NVIM_LOG_FILE AZALEA_BACKUP_ROOT LUA_PATH LUA_CPATH LUA_INIT
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" NVIM_APPNAME=azalea-live
export XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data" XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
export XDG_CONFIG_DIRS="$tmp/config-dirs" XDG_DATA_DIRS="$tmp/data-dirs"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR"
cd "$tmp"
"$NVIM_BIN" --version | head -1
clangd --version
clang-format --version
sh "$AZALEA_ROOT/install.sh" --install --plugin-cache "$AZALEA_PLUGIN_CACHE"

if [ -n "${AZALEA_PARSER_CACHE:-}" ]; then
  (cd "$AZALEA_ROOT" && "$NVIM_BIN" --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua)
fi

project() {
  src="$HOME/$1"
  build="$HOME/$2"
  git init -q "$src"
  cat >"$src/CMakeLists.txt" <<EOF
cmake_minimum_required(VERSION 3.15)
project(example C CXX)
add_executable(example main.$3)
target_compile_definitions(example PRIVATE AZ_FIELD=database_member)
EOF
  if [ "$3" = cpp ]; then
    cat >"$src/main.cpp" <<'EOF'
namespace model { struct Example { int AZ_FIELD; }; }
int main(){model::Example value{0};return value.AZ_FIELD;}
EOF
    echo 'target_sources(example PRIVATE first.cpp second.cpp)' >>"$src/CMakeLists.txt"
    echo 'inline int leaf(int x) { return x + 1; }' >"$src/shared.hpp"
    for caller in first second; do
      printf '#include "shared.hpp"\nint call_%s() { return leaf(1); }\n' "$caller" >"$src/$caller.cpp"
    done
  else
    cat >"$src/main.c" <<'EOF'
struct Example { int AZ_FIELD; };
int main(void){struct Example value={0};return value.AZ_FIELD;}
EOF
  fi
  printf 'BasedOnStyle: LLVM\nIndentWidth: 5\nAllowShortFunctionsOnASingleLine: None\n' >"$src/.clang-format"
  cmake -S "$src" -B "$build" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
  cmake --build "$build"
  test -s "$build/compile_commands.json"
}
project 'C project' 'C project' c
project 'Cpp [1]' 'outside build' cpp
if command -v ccls >/dev/null; then
  ccls --version
  project alternate alternate cpp
else
  echo 'UNAVAILABLE ccls executable'
fi
profile="$XDG_CONFIG_HOME/$NVIM_APPNAME/lua/azalea/local.lua"
cat > "$profile" <<'LUA'
return {
  projects = {
    ["~/Cpp [1]"] = {
      cpp_lsp = {
        server = "clangd", cmd = vim.fn.exepath("clangd"),
        args = { "--compile-commands-dir=" .. vim.env.HOME .. "/outside build" },
      },
      toolchains = { clang_format = vim.fn.exepath("clang-format") },
    },
    ["~/alternate"] = { cpp_lsp = { server = "ccls", cmd = vim.fn.exepath("ccls") } },
  },
}
LUA
run() {
  timeout -k 2 90 "$NVIM_BIN" --headless -i NONE --cmd 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/live.lua")'
  test -f "$HOME/passed"
  rm "$HOME/passed"
}
run
printf 'return { autoformat = true }\n' > "$profile"
run
