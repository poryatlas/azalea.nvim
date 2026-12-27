-- Invoked by the provisioned core suite after VimEnter.
local api, uv, fn = vim.api, vim.uv, vim.fn
local health = require("azalea.health")
local config = require("azalea.config")
local original_path = vim.env.PATH
local system, now = vim.system, uv.hrtime

-- Exercise exact deadline boundaries without relying on host scheduling.
local function deadlines()
  local cutoff = 4600e6
  local clock, spawned, callback = 4450e6, 0, nil
  uv.hrtime = function()
    return clock
  end
  vim.system = function(_, _, done)
    spawned = spawned + 1
    callback = done
    clock = cutoff
    done({ code = 0, stdout = "too late" })
    return {
      kill = function() end,
      is_closing = function()
        return true
      end,
    }
  end
  for _, remaining in ipairs({ 150, 149, 0 }) do
    clock = cutoff - remaining * 1e6
    local job = { cmd = { "skipped" } }
    health._probe({ job }, cutoff)
    assert(spawned == 0 and job.error:find("skipped"), "late launch")
  end
  clock = cutoff - 151e6
  local job = { cmd = { "callback" } }
  health._probe({ job }, cutoff)
  assert(spawned == 1 and not job.result and job.error)
  local frozen = job.error
  callback({ code = 0, stdout = "stale" })
  assert(not job.result and job.error == frozen, "late callback changed the result")
  vim.system, uv.hrtime = system, now
end
deadlines()

local tmp = fn.tempname()
local function project(name, version)
  local path = tmp .. "/" .. name
  fn.mkdir(path .. "/.git", "p")
  assert(fn.writefile({ "#!/bin/sh", "echo " .. version }, path .. "/fzf") == 0)
  assert(fn.setfperm(path .. "/fzf", "rwx------") == 1)
  config.options.projects[path] = { toolchains = { fzf = path .. "/fzf" } }
  vim.cmd.new()
  vim.cmd.edit(fn.fnameescape(path .. "/file"))
  return path, api.nvim_get_current_win()
end
local a, win_a = project("first", "0.36.0")
local b, win_b = project("second", "0.35.9")
local flash = package.loaded.flash

local health_report = dofile(vim.env.AZALEA_ROOT .. "/tests/health_report.lua")
local function report()
  local text = table.concat(health_report(), "\n")
  assert(original_path == vim.env.PATH and flash == package.loaded.flash, "health changed runtime state")
  return text
end
local function contains(text, token)
  assert(text:find(token, 1, true), "missing " .. token .. "\n" .. text)
end

api.nvim_set_current_win(win_a)
local commands = {}
vim.system = function(cmd, opts, done)
  commands[#commands + 1] = cmd
  return system(cmd, opts, done)
end
local ok = report()
vim.system = system
for _, token in ipairs({
  "0.12.6",
  "local.lua",
  "copy-only",
  "winborder",
  "ui2",
  "TMPDIR",
  "inode",
  "unprovisioned",
  "lazy-ready",
  "loaded",
  a .. "/fzf",
  "0.36.0",
}) do
  contains(ok, token)
end
assert(not ok:find("ERROR"), ok)
local pins = 0
for _, cmd in ipairs(commands) do
  if cmd[2] == "--no-pager" then
    -- A Gitsigns job for the original buffer may finish during the report.
    assert(cmd[3] == "--no-optional-locks" and vim.list_contains(cmd, "rev-parse"), vim.inspect(cmd))
  elseif cmd[2] == "-C" then
    assert(cmd[4] == "rev-parse" and cmd[5] == "HEAD")
    pins = pins + 1
  else
    assert(cmd[2] == "--version" or vim.fs.basename(cmd[1]) == "df", vim.inspect(cmd))
  end
end
assert(pins == 16, "expected sixteen read-only Git probes")
for _, plugin in ipairs(require("azalea.plugin_manifest")) do
  contains(ok, plugin.name)
end
contains(report(), a .. "/fzf")
contains(ok, "C/C++ Tree-sitter")
contains(ok, "save formatting disabled")
contains(ok, "clang_format")
contains(ok, "clangd")
config.options.projects[a].cpp_lsp = { server = "ccls", cmd = a .. "/fzf" }
config.options.projects[a].toolchains.clang_format = a .. "/missing-format"
local broken = report()
contains(broken, "ccls (project")
contains(broken, "unexpected executable")
contains(broken, "missing-format")
assert(not broken:find("clangd (", 1, true))
config.options.projects[a].cpp_lsp = nil
config.options.projects[a].toolchains.clang_format = nil
api.nvim_set_current_win(win_b)
local outdated = report()
contains(outdated, b .. "/fzf")
contains(outdated, "ERROR")
contains(outdated, "0.35.9")
assert(not outdated:find(a .. "/fzf", 1, true))
local tools = config.options.projects[b].toolchains
tools.git = b .. "/no-git"
local unverified = report()
contains(unverified, tools.git)
contains(unverified, "ERROR")
local _, count = unverified:gsub("unverified", "")
assert(count >= 16 and not unverified:find("lazy-ready", 1, true), unverified)
tools.git = nil
local resolver = require("azalea.core.toolchains")
local resolve = resolver.resolve
resolver.resolve = function(name, opts)
  if name == "git" then
    return {
      name = name,
      status = "missing",
      source = "none",
      managed_tier = "unprovisioned",
      error = "No Git in PATH",
    }
  end
  return resolve(name, opts)
end
local missing = report()
resolver.resolve = resolve
contains(missing, "No Git in PATH")
local _, absent = missing:gsub("unverified", "")
assert(absent >= 16 and not missing:find("lazy-ready", 1, true), missing)

-- Mutate only the test installation. Health must inspect even inactive entries.
api.nvim_set_current_win(win_a)
local base = fn.stdpath("data") .. "/lazy/"
local entry = base .. "flash.nvim/" .. require("azalea.lazy").entry("flash.nvim")
assert(uv.fs_rename(entry, entry .. ".saved"))
local gone = report()
contains(gone, "missing")
contains(gone, "ERROR")
assert(fn.writefile({ "return {" }, entry) == 0)
local invalid = report()
contains(invalid, "ERROR")
contains(invalid, "flash.nvim")
assert(uv.fs_rename(entry .. ".saved", entry))
local head = base .. "catppuccin/.git/HEAD"
local previous = fn.readfile(head)
assert(fn.writefile({ string.rep("a", 40) }, head) == 0)
local mismatch = report()
assert(fn.writefile(previous, head) == 0)
contains(mismatch, "sha-mismatch")
contains(mismatch, "ERROR")
api.nvim_set_current_win(win_b)

-- An unresponsive direct child and a grandchild holding the output pipe
-- run concurrently. Measure child escalation independently of report time.
local function executable(name, body)
  tools[name] = b .. "/" .. name
  assert(fn.writefile({ "#!/bin/sh", body }, tools[name]) == 0)
  assert(fn.setfperm(tools[name], "rwx------") == 1)
end
executable("rg", "trap '' TERM; exec sleep 12")
executable("fd", "(sleep 5.4; echo delayed) & exit 0")
local killed, late
vim.system = function(cmd, opts, done)
  local start = now()
  return system(cmd, opts, function(result)
    if cmd[1] == b .. "/rg" then
      killed = { signal = result.signal, ms = (now() - start) / 1e6 }
    elseif cmd[1] == b .. "/fd" then
      late = true
    end
    done(result)
  end)
end
local timed = report()
vim.system = system
assert(killed and killed.signal == 9 and killed.ms <= 2000, vim.inspect(killed))
assert(not late, "health waited for descendant-held pipes")
contains(timed, "timed out")
contains(timed, "WARNING")
api.nvim_set_current_win(win_a)
local next_report = report()
assert(
  vim.wait(3000, function()
    return late
  end),
  "descendant callback never arrived"
)
assert(next_report == table.concat(api.nvim_buf_get_lines(0, 0, -1, false), "\n"))
assert(not next_report:find("delayed", 1, true))
-- A rerun cannot inherit the last project's overrides when its source is gone.
api.nvim_win_close(win_a, true)
local host_only = report()
contains(host_only, "host-only")
assert(not host_only:find(a .. "/fzf", 1, true) and not host_only:find(b .. "/fzf", 1, true))
-- The fallback must be the original window's local cwd, even after a tab switch.
api.nvim_set_current_win(win_b)
vim.cmd.enew()
vim.cmd.lcd(fn.fnameescape(a))
contains(report(), a .. "/fzf")
vim.cmd.bwipeout()
for _, win in ipairs({ win_a, win_b }) do
  if api.nvim_win_is_valid(win) then
    api.nvim_win_close(win, true)
  end
end
config.options.projects[a], config.options.projects[b] = nil, nil
