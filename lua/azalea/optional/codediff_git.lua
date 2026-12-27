-- CodeDiff 4.2.2 hardcodes "git" in these four Lua functions and captures
-- references to them across modules. Keep its argv, callbacks and stdin
-- handling, and scope executable resolution to those functions only.
local tools = require("azalea.core.toolchains")

local function bind(argv, cwd)
  assert(argv[1] == "git", "Unexpected CodeDiff process, check the pinned Git adapter")
  local pos = argv[2] == "--no-optional-locks" and 3 or 2
  if argv[pos] == "-C" then
    local dir = argv[pos + 1]
    cwd = dir:sub(1, 1) == "/" and dir or vim.fs.joinpath(cwd or vim.fn.getcwd(), dir)
  end
  local tool = tools.git(cwd)
  if tool.status ~= "ok" then
    return tool.error
  end
  argv[1] = tool.path
end

local function systemlist(argv)
  if bind(argv) then
    -- CodeDiff treats an empty list as a failed root lookup or no candidates.
    return {}
  end
  return vim.fn.systemlist(argv)
end

local function system(argv, opts, done)
  if vim.in_fast_event() then
    vim.schedule(function()
      system(argv, opts, done)
    end)
    return
  end
  local err = bind(argv, opts.cwd)
  if err then
    vim.schedule(function()
      done({ code = 1, signal = 0, stdout = "", stderr = err })
    end)
    return
  end
  return vim.system(argv, opts, done)
end

local function setup()
  local runner = require("codediff.core.git.runner")
  local repository = require("codediff.core.git.repository")
  local worktree = require("codediff.core.git.worktree")
  local proxy = setmetatable({
    system = system,
    fn = setmetatable({ systemlist = systemlist }, { __index = vim.fn }),
  }, { __index = vim })
  local env = setmetatable({ vim = proxy }, { __index = _G })
  -- LuaJIT's function environments leave global vim and PATH untouched.
  local function scope(fn)
    assert(type(fn) == "function", "CodeDiff Git API mismatch, check the pinned revision")
    setfenv(fn, env)
  end
  scope(runner.run_async)
  scope(runner.run_sync)
  scope(repository.get_git_root_sync)
  scope(worktree.apply_patch)
end

return setup
