local fn = vim.fn
local projects = require("azalea.config").options.projects
local rg = fn.exepath("rg")
assert(rg ~= "", "ripgrep is required for the selective replacement test")

for _, launcher in ipairs({ "GrugFar", "sr" }) do
  local root = vim.env.HOME .. "/replace " .. launcher
  local wrapper = root .. "/rg"
  local selected, skipped = root .. "/selected.txt", root .. "/skipped.txt"
  local other = vim.env.HOME .. "/other-" .. launcher
  fn.mkdir(other, "p")
  fn.writefile({ "unrelated data" }, other .. "/selected.txt")
  fn.mkdir(root .. "/.git", "p")
  fn.writefile({ "selected needle" }, selected)
  fn.writefile({ "skipped needle" }, skipped)
  fn.writefile(
    { "#!/bin/sh", '[ "$1" = --version ] || pwd > "$0.cwd"', "exec " .. fn.shellescape(rg) .. ' "$@"' },
    wrapper
  )
  assert(fn.setfperm(wrapper, "rwx------") == 1)
  projects[root] = { toolchains = { rg = wrapper } }

  vim.cmd.edit(root .. "/source.txt")
  vim.cmd.lcd(fn.fnameescape(other))
  local initial = vim.api.nvim_get_current_win()
  local cwd = fn.getcwd()
  assert(cwd ~= root)
  if launcher == "GrugFar" then
    vim.cmd("GrugFar")
  else
    vim.api.nvim_feedkeys(vim.g.mapleader .. "sr", "mx", false)
  end
  assert(fn.getcwd() == root and fn.haslocaldir() == 1, "replacement panel must use project lcd")
  local instance = require("grug-far").get_instance(vim.api.nvim_get_current_buf())
  instance:when_ready(function()
    instance:update_input_values({
      search = "needle",
      replacement = "patched",
      filesFilter = "*.txt",
      paths = launcher == "sr" and "selected.txt skipped.txt" or "",
    }, true)
    instance:search()
  end)
  assert(
    vim.wait(4000, function()
      local info = instance:get_status_info()
      return info.status ~= "progress" and info.stats and info.stats.files == 2 and info.stats.matches == 2
    end),
    vim.inspect(instance:get_status_info()) .. vim.inspect(fn.getline(1, "$"))
  )
  assert(fn.readfile(wrapper .. ".cwd")[1] == root)
  assert(fn.search("selected patched", "w") > 0, "missing replacement preview")
  assert(fn.readfile(selected)[1] == "selected needle")
  instance:sync_line()
  -- Change cwd between Grug Far's asynchronous read and write.
  vim.api.nvim_set_current_win(initial)
  assert(vim.wait(2000, function()
    return instance:get_status_info().status ~= "progress"
  end))
  assert(fn.readfile(other .. "/selected.txt")[1] == "unrelated data", "sync wrote outside the project")
  assert(fn.readfile(selected)[1] == "selected patched")
  assert(fn.readfile(skipped)[1] == "skipped needle")
  instance:close()
  assert(vim.api.nvim_get_current_win() == initial and fn.getcwd() == cwd)
  projects[root] = nil
end
