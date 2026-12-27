-- Run explicitly from the checkout with nvim -u NONE -i NONE -l scripts/parsers.lua.
-- --prepare populates a private transport cache without touching the installation.
local fn, uv = vim.fn, vim.uv
local syntax = dofile("lua/azalea/treesitter.lua")
local prepare = arg[1] == "--prepare"
assert(#arg == 0 or (prepare and #arg == 1), "usage: scripts/parsers.lua [--prepare]")
local cache = vim.env.AZALEA_PARSER_CACHE
local mirrors = vim.env.AZALEA_PLUGIN_CACHE
local git = vim.env.GIT_BIN or "git"
local lock = vim.json.decode(table.concat(fn.readfile("lazy-lock.json"), "\n"))

local function run(cmd, opts)
  local result = vim.system(cmd, opts):wait(120000)
  assert(result.code == 0 and result.signal == 0, table.concat(cmd, " ") .. "\n" .. (result.stderr or ""))
  return result.stdout
end

local function plugin(name, file)
  local dir = fn.stdpath("data") .. "/lazy/" .. name
  local sha = lock[name].commit
  if prepare and mirrors then
    dir = mirrors .. "/" .. name .. ".git"
  else
    local head = vim.trim(run({ git, "-C", dir, "rev-parse", "HEAD" }))
    assert(head == sha, name .. " revision mismatch, run sh install.sh --install first")
  end
  return run({ git, "--no-replace-objects", "-C", dir, "show", sha .. ":" .. file })
end

-- Read grammar pins and queries directly from the locked objects, including
-- C query inheritance in C++. A dirty checkout cannot alter the staged pair.
local parsers = assert(loadstring(plugin("nvim-treesitter", "lua/nvim-treesitter/parsers.lua")))()
local function fetch(base, lang)
  local info = parsers[lang].install_info
  local dir = base .. "/tree-sitter-" .. lang .. ".git"
  assert(info.revision:match("^[a-f0-9]+$") and #info.revision == 40)
  run({ git, "init", "--bare", "-q", dir })
  run({ git, "-C", dir, "fetch", "--depth=1", "--no-tags", info.url, info.revision .. ":refs/heads/pinned" })
end

if prepare then
  assert(cache and cache:sub(1, 1) == "/", "Set AZALEA_PARSER_CACHE to a new absolute directory")
  local root = assert(uv.cwd())
  local parent = assert(uv.fs_realpath(vim.fs.dirname(cache)))
  assert(parent ~= root and not vim.startswith(parent, root .. "/"), "Keep the grammar cache outside the checkout")
  assert(uv.fs_mkdir(cache, 448))
  for _, lang in ipairs(syntax.languages) do
    fetch(cache, lang)
  end
  print("Prepared C and C++ grammar cache at " .. cache)
  return
end

local base = syntax.base
fn.mkdir(base, "p", "0700")
local stage = assert(uv.fs_mkdtemp(base .. "/set.XXXXXX"))
local function build(lang)
  local work = stage .. "/work"
  assert(uv.fs_mkdir(work, 448))
  if not cache then
    fetch(work, lang)
  end
  local dir = (cache or work) .. "/tree-sitter-" .. lang .. ".git"
  local revision = parsers[lang].install_info.revision
  local archive = run({ git, "--no-replace-objects", "-C", dir, "archive", revision, "src" })
  run({ "tar", "-xf", "-" }, { stdin = archive, cwd = work })
  local output = stage .. "/parser/" .. lang .. ".so"
  local cc = { vim.env.CC or "cc", "-shared", "-fPIC", "-Os", "-Isrc", "-o", output, "src/parser.c" }
  if uv.fs_stat(work .. "/src/scanner.c") then
    table.insert(cc, "src/scanner.c")
  end
  run(cc, { cwd = work })
  assert(fn.delete(work, "rf") == 0)
  assert(uv.fs_mkdir(stage .. "/queries/" .. lang, 448))
  for _, group in ipairs(syntax.groups) do
    local file = "queries/" .. lang .. "/" .. group .. ".scm"
    local content = group == "textobjects" and plugin("nvim-treesitter-textobjects", file)
      or plugin("nvim-treesitter", "runtime/" .. file)
    local handle = assert(io.open(stage .. "/" .. file, "wb"))
    assert(handle:write(content))
    assert(handle:close())
  end
end

local function publish()
  assert(uv.fs_mkdir(stage .. "/parser", 448))
  assert(uv.fs_mkdir(stage .. "/queries", 448))
  for _, lang in ipairs(syntax.languages) do
    build(lang)
  end
  vim.opt.runtimepath:prepend(stage)
  local record = { name = vim.fs.basename(stage), pins = syntax.pins(lock), digest = syntax.digest(stage) }
  for _, lang in ipairs(syntax.languages) do
    assert(vim.treesitter.language.add(lang, { path = stage .. "/parser/" .. lang .. ".so" }))
    local abi = vim.treesitter.language.inspect(lang).abi_version
    assert(syntax.compatible(abi), "Incompatible " .. lang .. " parser ABI")
    for _, group in ipairs(syntax.groups) do
      assert(vim.treesitter.query.get(lang, group), lang .. " missing " .. group)
    end
    record[lang] = { revision = parsers[lang].install_info.revision, abi = abi }
    print(lang .. " parser ABI " .. abi .. " and queries verified at " .. record[lang].revision)
  end
  -- Commit both languages in one rename. Existing editors can keep reading
  -- their previous generation, even if a second build runs concurrently.
  local tmp = stage .. "/current.json"
  assert(fn.writefile({ vim.json.encode(record) }, tmp) == 0)
  assert(uv.fs_rename(tmp, base .. "/current.json"))
end

local ok, err = xpcall(publish, debug.traceback)
if not ok then
  fn.delete(stage, "rf")
  error(err)
end
print("Activated " .. stage .. ". Restart Neovim to use this generation.")
