-- A real, disposable index. Keep the editor cwd outside the project.
local api, fn = vim.api, vim.fn
local root = vim.env.HOME .. "/Git project"
local config = require("azalea.config").options
-- A second, fresh editor reopens the fixture without a bare git on PATH.
if vim.env.AZALEA_TEST_GIT then
  assert(fn.executable("git") == 0)
  config.toolchains.git = vim.env.AZALEA_TEST_GIT
  vim.cmd.edit(root .. "/tracked.txt")
  local signs = require("gitsigns")
  assert(
    vim.wait(5000, function()
      return #(signs.get_hunks() or {}) == 1
    end),
    "No hunks using an absolute Git path"
  )
  assert(fn.maparg("<leader>hs", "n", false, true).callback)
  assert(vim.g.fugitive_git_executable[1] == config.toolchains.git)
  return
end
local function git(...)
  local cmd = { "git", "-C", root, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid", ... }
  local result = vim.system(cmd, { text = true }):wait(3000)
  assert(result.code == 0, result.stderr)
  return result.stdout
end
fn.mkdir(root, "p")
git("init", "-q")
local file = root .. "/tracked.txt"
local lines = {}
for i = 1, 40 do
  lines[i] = "line " .. i
end
fn.writefile(lines, file)
fn.writefile(lines, root .. "/large.txt")
git("add", "--", "tracked.txt", "large.txt")
git("commit", "-qm", "test: add two files")
local wrapper = root .. "/project git"
fn.writefile({ "#!/bin/sh", 'echo "$*" >> "$HOME/git-calls"', 'exec git "$@"' }, wrapper)
assert(fn.setfperm(wrapper, "rwx------") == 1)
config.projects[root] = { toolchains = { git = wrapper } }
-- A different binding in the editor cwd must not be used by Gitsigns
-- to infer the capabilities of the project executable.
local cwd_git = vim.env.HOME .. "/cwd git"
local cwd_log = vim.env.HOME .. "/cwd-git-calls"
local outside = vim.env.HOME .. "/unrelated cwd"
fn.mkdir(outside, "p")
vim.cmd.cd(outside)
fn.writefile({ "#!/bin/sh", 'echo "$*" >> "$HOME/cwd-git-calls"', 'exec git "$@"' }, cwd_git)
assert(fn.setfperm(cwd_git, "rwx------") == 1)
config.projects[outside] = { toolchains = { git = cwd_git } }
lines[2], lines[36] = "first edit", "second edit"
fn.writefile(lines, file)
vim.cmd.edit(file)
local signs = require("gitsigns")
local function hunks(n)
  return vim.wait(5000, function()
    return #(signs.get_hunks() or {}) == n
  end)
end
assert(hunks(2), "Gitsigns did not detect two changes")
assert(not vim.tbl_contains(fn.filereadable(cwd_log) == 1 and fn.readfile(cwd_log) or {}, "--version"))
local function invoke(lhs)
  local mapping = fn.maparg(lhs, "n", false, true)
  assert(mapping.buffer == 1 and mapping.callback, lhs)
  mapping.callback()
end
invoke("]c")
assert(vim.wait(2000, function()
  return fn.line(".") == 2
end))
local function preview(key, kind)
  invoke(key)
  local win
  assert(
    vim.wait(3000, function()
      for _, w in ipairs(api.nvim_list_wins()) do
        if vim.w[w].gitsigns_preview == kind then
          win = w
          return true
        end
      end
    end),
    "No " .. kind .. " preview"
  )
  local cfg = api.nvim_win_get_config(win)
  assert(cfg.border[1] == "╭" and cfg.footer[1][1]:find("Esc"))
  return win
end
local listeners = vim.on_key()
local function escape(win)
  api.nvim_feedkeys("\27", "mxt", false)
  local flushed = false
  vim.schedule(function()
    flushed = true
  end)
  assert(vim.wait(1000, function()
    return flushed
  end))
  if win then
    assert(not api.nvim_win_is_valid(win), "Esc did not close Git preview")
    assert(vim.on_key() == listeners, "Leaked Git preview listener")
  end
end
local other = api.nvim_open_win(api.nvim_create_buf(false, true), false, {
  relative = "editor",
  row = 0,
  col = 0,
  width = 12,
  height = 1,
})
local origin = api.nvim_get_current_win()
local hunk = preview("<leader>hp", "hunk")
api.nvim_set_current_win(other)
escape()
assert(api.nvim_win_is_valid(hunk), "Esc in another window closed the Git preview")
api.nvim_set_current_win(origin)
escape(hunk)
assert(api.nvim_win_is_valid(other))
api.nvim_win_close(other, true)
hunk = preview("<leader>hp", "hunk")
api.nvim_set_current_win(hunk)
escape(hunk)
assert(api.nvim_get_current_win() == origin)
hunk = preview("<leader>hp", "hunk")
api.nvim_win_set_cursor(0, { 3, 0 })
api.nvim_exec_autocmds("CursorMoved", { buffer = 0 })
assert(not api.nvim_win_is_valid(hunk) and vim.on_key() == listeners, "Git preview survived cursor movement")
api.nvim_win_set_cursor(0, { 2, 0 })
invoke("<leader>hs")
assert(hunks(1), "hunk not staged")
local staged = git("diff", "--cached")
assert(staged:find("first edit") and not staged:find("second edit"), staged)
assert(git("diff"):find("second edit"))
local calls = table.concat(fn.readfile(vim.env.HOME .. "/git-calls"), "\n")
assert(calls:find("apply") and not calls:find("blame"), calls)
invoke("]c")
assert(vim.wait(2000, function()
  return fn.line(".") == 36
end))
invoke("<leader>hr")
assert(vim.wait(2000, function()
  return fn.getline(36) == "line 36"
end))
vim.cmd.write()
assert(git("diff") == "" and git("diff", "--cached") == staged)
assert(fn.maparg("<leader>hb", "n", false, true).callback)
api.nvim_win_set_cursor(0, { 10, 0 })
local escaped = false
vim.keymap.set("n", "<Esc>", function()
  escaped = true
end, { buffer = 0 })
local blame = preview("<leader>hb", "blame")
local content = table.concat(api.nvim_buf_get_lines(api.nvim_win_get_buf(blame), 0, -1, false), "\n")
assert(content:find("Fixture", 1, true), "No blame for original line")
escape(blame)
assert(escaped, "Git preview swallowed the user's Esc mapping")
vim.keymap.del("n", "<Esc>", { buffer = 0 })
assert(table.concat(fn.readfile(vim.env.HOME .. "/git-calls"), "\n"):find("blame"))
assert(vim.g.fugitive_git_executable[1] == wrapper)
for _, name in ipairs({ "Git", "Gclog", "Gdiffsplit" }) do
  assert(fn.exists(":" .. name) == 2, name)
end
assert(fn.FugitiveHead() == vim.trim(git("symbolic-ref", "--short", "HEAD")))
local source = api.nvim_get_current_buf()
vim.cmd("Gdiffsplit HEAD")
assert(vim.wait(3000, function()
  return #api.nvim_list_wins() == 2 and vim.wo.diff
end))
assert(vim.o.diffopt:find("inline:char,linematch:40", 1, true))
-- Fugitive jumps to a revision or status buffer. Return to the actual
-- working file before issuing the next repository command.
local function back()
  vim.cmd("cclose")
  vim.cmd("silent only!")
  vim.cmd("diffoff!")
  vim.cmd.buffer(source)
end
back()
vim.cmd("Git")
assert(vim.bo.filetype == "fugitive")
local status = api.nvim_buf_get_lines(0, 0, -1, false)
assert(vim.list_contains(status, "Staged (1)") and vim.list_contains(status, "M tracked.txt"), vim.inspect(status))
back()
vim.cmd("Gclog")
local history = fn.getqflist()
assert(#history == 1 and history[1].valid == 1 and history[1].text == "test: add two files", vim.inspect(history))
back()
-- The earlier reset left only a staged change. Give difftool a worktree
-- change too, then verify that the native quickfix entry points to it.
api.nvim_buf_set_lines(source, 36, 37, false, { "working change" })
vim.cmd.write()
vim.cmd("Git difftool --name-status")
local diff = fn.getqflist()
assert(#diff == 1 and diff[1].valid == 1 and diff[1].bufnr == source and diff[1].text == "M", vim.inspect(diff))
back()
calls = table.concat(fn.readfile(vim.env.HOME .. "/git-calls"), "\n")
assert(calls:find(" status ") and calls:find(" log ") and calls:find("--name-status", 1, true), calls)
config.largefile.max_lines = 40
vim.cmd.edit(root .. "/large.txt")
assert(vim.b.azalea_largefile)
vim.wait(300)
assert(not fn.maparg("<leader>hs", "n", false, true).callback)
assert(not require("gitsigns.cache").cache[api.nvim_get_current_buf()])
local other = vim.env.HOME .. "/Other project"
fn.mkdir(other, "p")
config.projects[other] = { toolchains = { git = cwd_git } }
vim.cmd.file(other .. "/renamed.txt")
assert(vim.g.fugitive_git_executable[1] == cwd_git, "Fugitive kept the old project's Git after :file")
vim.cmd.file(root .. "/renamed.txt")
assert(vim.g.fugitive_git_executable[1] == wrapper)
-- Populate b:git_dir before leaving the configured repository. The target
-- has no override, and neither the previous buffer path nor the cwd applies.
assert(fn.FugitiveGitDir() == root .. "/.git")
config.projects[other] = nil
assert(vim.system({ "git", "init", "-q", other }):wait(3000).code == 0)
vim.cmd.file(other .. "/host.txt")
assert(vim.g.fugitive_git_executable[1] == fn.exepath("git"), "Fugitive reused a stale git_dir")
assert(fn.FugitiveGitDir() == other .. "/.git")
print("PASS Git hunk navigation, preview, stage, reset, blame, status, history, diffs and large-file behavior")
