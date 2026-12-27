-- CodeDiff 4.2.2 hardcodes "git" in these four Lua functions and captures
-- references to them across modules. Keep its argv, callbacks and stdin
-- handling, and scope executable resolution to those functions only.
local tools = require("azalea.core.toolchains")
local M = {}
local completion_dir

-- Reuse the pinned parser for separated and inline options, repeated flags
-- and the -- delimiter. Only the value of the global repo option matters
-- here. Leave subcommand validation and argument dispatch to CodeDiff.
local ap = require("codediff.core.argparse")
local selector = ap.new("CodeDiff")
  :arg(ap.Arg.new("repo"):long("repo"):short("C"))
  :arg(ap.Arg.new("base"):long("base"):short("b"))
  :arg(ap.Arg.new("remote"):long("remote"))
  :arg(ap.Arg.flag("reverse"):long("reverse"):short("r"))
  :arg(ap.Arg.new("operands"):action(ap.action.APPEND))
for _, flag in ipairs({ "inline", "side-by-side", "exit-on-close", "staged", "cached", "all" }) do
  selector:arg(ap.Arg.flag(flag):long(flag))
end

function M.target(args)
  local matches, err = selector:parse(args)
  if not matches then
    return nil, tostring(err)
  end
  local dir = require("codediff.commands.parse").to_global_opts(matches).repo
  if not dir then
    local project, reason = tools.project()
    if reason then
      return nil, reason
    end
    -- CodeDiff tries the current file before cwd. A Git checkout may have
    -- no project override, or be nested inside a broader configured tree.
    local file = vim.api.nvim_buf_get_name(0)
    if file ~= "" and vim.bo.buftype == "" then
      local repo = vim.fs.root(vim.uv.fs_realpath(file) or file, ".git")
      if repo and (not project or vim.fs.relpath(project, repo)) then
        project = repo
      end
    end
    dir = project or vim.fn.getcwd()
  end
  return dir, tools.git(dir).error
end

function M.complete(arg, line, pos)
  -- Neovim unescapes whitespace in opts.fargs. Use the same Ex parser here.
  local parsed = vim.api.nvim_parse_cmd(line:sub(1, pos), {})
  local args = parsed.args
  if arg ~= "" then
    table.remove(args)
  end
  -- The plugin splits prior tokens on whitespace, but only uses their
  -- shapes for completion. Preserve escaped paths as single tokens.
  local prior = { parsed.cmd }
  for _, token in ipairs(args) do
    prior[#prior + 1] = token:gsub("%s", "_")
  end
  -- The selector requires a value for --base, while the completion engine
  -- expects that option to remain pending in the prior tokens.
  if args[#args] == "--base" or args[#args] == "-b" then
    args[#args + 1] = arg
  end
  local dir, err = M.target(args)
  if err then
    if not dir and (args[#args] == "-C" or args[#args] == "--repo") then
      return vim.fn.getcompletion(arg, "dir")
    end
    return {}
  end
  local commands = require("codediff.commands")
  local saved = completion_dir
  completion_dir = dir
  local ok, values = pcall(commands.complete, arg, table.concat(prior, " ") .. " " .. arg)
  completion_dir = saved
  if not ok then
    error(values)
  end
  return values
end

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
  -- 4.2.2 seeds revision completion from getcwd() even with --repo.
  -- Replace only that synchronous probe. Subsequent ref queries already
  -- receive the discovered root, and no window or process cwd changes.
  if completion_dir and argv[2] == "-C" and argv[5] == "--show-toplevel" then
    argv[3] = completion_dir
  end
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

function M.setup()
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

return M
