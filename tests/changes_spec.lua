local api, fn = vim.api, vim.fn
local changes = require("azalea.core.changes")
local first = vim.env.HOME .. "/changes [1] #% $.txt"
local second = vim.env.HOME .. "/second.txt"
local third = vim.env.HOME .. "/third.txt"
local seconds = 1600000000
local function disk(path, line)
  seconds = seconds + 100
  assert(fn.writefile({ line }, path) == 0)
  assert(vim.uv.fs_utime(path, seconds, seconds))
end
local function press(keys)
  api.nvim_feedkeys(vim.keycode(keys), "mx", false)
  assert(vim.v.errmsg == "", vim.v.errmsg)
end
local function text(buf)
  return table.concat(api.nvim_buf_get_lines(buf or 0, 0, -1, false), "\n")
end
local function wait(callback)
  assert(vim.wait(1500, callback, 10), vim.bo.filetype .. "\n" .. text() .. "\n" .. fn.execute("messages"))
end
local function history()
  press("<Space>fc")
  wait(function()
    return vim.bo.filetype == "azalea_changes" and text():find("changes [1]", 1, true)
  end)
end
local function select_row(name)
  for i, line in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
    if line:find("!", 1, true) and line:find(name, 1, true) then
      api.nvim_win_set_cursor(0, { i, 0 })
      return
    end
  end
  error("Missing pending row for " .. name .. " in " .. text())
end
local function count()
  return select(2, text():gsub("!", ""))
end

disk(first, "initial")
vim.cmd.edit({ args = { first }, magic = { file = false } })
local a = api.nvim_get_current_buf()
disk(first, "changed on disk")
api.nvim_exec_autocmds("FocusGained", { group = "AzaleaChanges" })
wait(function()
  return text() == "changed on disk"
end)
assert(not package.loaded["azalea.core.changes_view"])
history()
assert(count() == 0 and text():find("autoread"), text())
press("q")
assert(api.nvim_get_current_buf() == a)
api.nvim_set_current_line("private draft A")
disk(second, "original B")
vim.cmd.edit(second)
local b = api.nvim_get_current_buf()
api.nvim_set_current_line("private draft B")
disk(third, "original C")
vim.cmd.edit(third)
local c = api.nvim_get_current_buf()
api.nvim_set_current_line("private draft C")

local notify, notices = vim.notify, {}
vim.notify = function(msg)
  notices[#notices + 1] = msg
end
disk(first, "external A")
disk(second, "external B")
assert(fn.delete(third) == 0)
api.nvim_exec_autocmds("FocusGained", { group = "AzaleaChanges" })
wait(function()
  return #notices > 0
end)
assert(#notices == 1 and notices[1]:find("3 file conflicts") and notices[1]:find("<Space>fc"), vim.inspect(notices))
assert(#api.nvim_list_wins() == 1 and api.nvim_get_current_buf() == c)
-- Deleted paths can emit FileChangedShell on every check. Rechecking the
-- same batch must neither prompt nor add another entry or notification.
vim.cmd.checktime()
vim.wait(120, function()
  return #notices > 1
end)
assert(#notices == 1, vim.inspect(notices))
history()
assert(count() == 3 and not text():find("private draft") and text():find("Missing on disk"), text())
assert(fn.getline(2):find("!") and fn.getline(4):find("!") and not fn.getline(5):find("!"))
assert(fn.getline("."):find("!"), "first conflict should be selected")
press("j")
assert(fn.line(".") == 3)
press("k")
assert(fn.line(".") == 2 and count() == 3, "moving up must not resolve a conflict")
press("q")
assert(text(a) == "private draft A" and text(b) == "private draft B" and text(c) == "private draft C")
assert(vim.bo[a].modified and vim.bo[b].modified and vim.bo[c].modified)
assert(fn.readfile(first)[1] == "external A")
history()
select_row("third")
press("d")
press("r")
assert(vim.bo.filetype == "azalea_changes" and count() == 3)
assert(fn.filereadable(third) == 0 and text(c) == "private draft C")

select_row("changes")
press("d")
assert(#api.nvim_list_tabpages() == 2 and #api.nvim_tabpage_list_wins(0) == 2, vim.inspect(notices))
local left = fn.win_getid(1)
local scratch = api.nvim_get_current_buf()
assert(vim.wo[left].diff and vim.wo.diff and api.nvim_win_get_buf(left) == a)
assert(text() == "external A" and vim.bo.readonly and not vim.bo.modifiable and vim.bo.buftype == "nofile")
press("q")
wait(function()
  return vim.bo.filetype == "azalea_changes" and count() == 3
end)
assert(not api.nvim_buf_is_valid(scratch) and #api.nvim_list_tabpages() == 1)
assert(fn.getline("."):find("changes"))
press("K")
wait(function()
  return count() == 2 and text():find("kept local")
end)
assert(text(a) == "private draft A" and vim.bo[a].modified and fn.readfile(first)[1] == "external A")

select_row("second")
press("r")
assert(text():find("Cancel") and text():find("Reload"), text())
press("<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes"
end)
assert(text(b) == "private draft B" and vim.bo[b].modified and count() == 2)
select_row("second")
press("r")
api.nvim_buf_set_lines(b, 0, -1, false, { "edited during confirmation" })
press("l<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes"
end)
assert(text(b) == "edited during confirmation" and vim.bo[b].modified and count() == 2)
select_row("second")
press("r")
disk(second, "newest external B")
press("l<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes" and text():find("changed again")
end)
assert(text(b) == "edited during confirmation" and count() == 2)
select_row("second")
press("r")
press("l<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes" and count() == 1 and text():find("reloaded")
end)
assert(text(b) == "newest external B" and not vim.bo[b].modified, vim.inspect(notices))
assert(text(c) == "private draft C" and vim.bo[c].modified and fn.filereadable(third) == 0)
press("<Esc>")
assert(api.nvim_get_current_buf() == c)
-- Keep local never grants permission to overwrite the newer file. Decline
-- Neovim's own overwrite prompt and verify that neither side was lost.
vim.cmd.buffer(a)
press(":write<CR>n")
assert(text(a) == "private draft A" and vim.bo[a].modified and fn.readfile(first)[1] == "external A")
vim.cmd.buffer(c)

-- A draft remains safe when later disk changes supersede an earlier decision.
disk(first, "external A2")
vim.cmd.checktime(a)
local switchbuf = vim.o.switchbuf
vim.o.switchbuf = "useopen,usetab"
vim.cmd.buffer(a)
local original = api.nvim_get_current_win()
history()
select_row("changes")
press("d")
assert(#api.nvim_list_tabpages() == 2 and not vim.wo[original].diff)
vim.cmd.split()
assert(not changes.before_save(), "must not close a user-created split")
vim.cmd.close()
assert(changes.before_save())
assert(api.nvim_get_current_win() == original and not vim.wo.diff)
vim.o.switchbuf = switchbuf
assert(#api.nvim_list_tabpages() == 1 and text(a) == "private draft A" and vim.bo[a].modified)
assert(fn.readfile(first)[1] == "external A2")
vim.cmd.bwipeout({ args = { tostring(a) }, bang = true })
vim.cmd.bwipeout({ args = { tostring(c) }, bang = true })
vim.cmd.buffer(b)
disk(second, "back from terminal")
api.nvim_exec_autocmds("TermLeave", { group = "AzaleaChanges" })
wait(function()
  return text() == "back from terminal"
end)
history()
assert(count() == 0 and text():match("second%.txt[^\n]*autoread"), text())
press("q")
assert(fn.delete(second) == 0)
vim.cmd.checktime(b)
history()
assert(count() == 0 and fn.getline(2):find("Path unavailable"), text())
press("q")
assert(text(b) == "back from terminal")
vim.cmd.bwipeout({ bang = true })

-- Deep paths share a clipped prefix at 40 columns. The names and buffer
-- numbers must remain visible, even for two identically named files.
local width = vim.o.columns
local files = {}
for _, relative in ipairs({ "left/options.lua", "right/options.lua", "right/keymaps.lua" }) do
  local full = vim.env.HOME .. "/packages/ui/src/diagnostics/" .. relative
  fn.mkdir(fn.fnamemodify(full, ":h"), "p")
  disk(full, "original")
  vim.cmd.edit(full)
  local buf = api.nvim_get_current_buf()
  api.nvim_set_current_line("draft " .. relative)
  disk(full, "external")
  vim.cmd.checktime(buf)
  files[#files + 1] = { buf = buf, label = "#" .. buf .. " " .. fn.fnamemodify(full, ":t") }
end
vim.o.columns = 40
press("<Space>fc")
wait(function()
  return vim.bo.filetype == "azalea_changes" and count() == 3
end)
for _, file in ipairs(files) do
  assert(text():find("! " .. file.label, 1, true), text())
end
select_row(files[1].label)
press("r")
assert(text():find(files[1].label, 1, true) and text():find("packages/ui/src/diagnostics/left", 1, true), text())
press("<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes" and count() == 3
end)
assert(text(files[1].buf) == "draft left/options.lua" and vim.bo[files[1].buf].modified)
press("q")
vim.o.columns = width

-- The file can disappear after confirmation, even after :edit! has
-- discarded a draft too large for Neovim's reload undo history.
local fragile = vim.env.HOME .. "/fragile.txt"
disk(fragile, "original")
vim.cmd.edit(fragile)
local draft = api.nvim_get_current_buf()
local lines = {}
for i = 1, 10001 do
  lines[i] = "draft line " .. i
end
api.nvim_buf_set_lines(draft, 0, -1, false, lines)
vim.bo.fileformat, vim.bo.endofline = "dos", false
disk(fragile, "new version")
vim.cmd.checktime(draft)
history()
select_row("fragile")
press("r")
api.nvim_create_autocmd("BufReadPre", {
  once = true,
  buffer = draft,
  callback = function()
    assert(fn.delete(fragile) == 0)
  end,
})
press("l<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes"
end)
assert(fn.filereadable(fragile) == 0)
assert(vim.deep_equal(api.nvim_buf_get_lines(draft, 0, -1, false), lines), "reload lost the draft")
assert(vim.bo[draft].modified and not vim.bo[draft].readonly)
assert(vim.bo[draft].fileformat == "dos" and not vim.bo[draft].endofline)
select_row("fragile")
press("q")

-- A successful read of a different version must not settle the conflict.
disk(fragile, "version to review")
vim.cmd.checktime(draft)
history()
select_row("fragile")
press("r")
api.nvim_create_autocmd("BufUnload", {
  once = true,
  buffer = draft,
  callback = function()
    disk(fragile, "different version")
  end,
})
press("l<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes" and count() == 4
end)
assert(vim.deep_equal(api.nvim_buf_get_lines(draft, 0, -1, false), lines) and vim.bo[draft].modified)
assert(fn.readfile(fragile)[1] == "different version")
-- Even after Keep local, the timestamp from the aborted read must not
-- allow a plain :write to overwrite a version we never reviewed.
select_row("fragile")
press("Kq")
assert(api.nvim_get_current_buf() == draft and vim.bo.readonly)
local wrote, failure = pcall(vim.cmd.write)
assert(not wrote and tostring(failure):find("E45") and fn.readfile(fragile)[1] == "different version")
assert(vim.bo.modified and vim.deep_equal(api.nvim_buf_get_lines(draft, 0, -1, false), lines))
disk(fragile, "confirmed version")
vim.cmd.checktime(draft)
history()
select_row("fragile")
press("r")
assert(text():find("Reload"), vim.inspect(notices))
press("l<CR>")
wait(function()
  return vim.bo.filetype == "azalea_changes" and count() == 3
end)
assert(text(draft) == "confirmed version" and not vim.bo[draft].modified and not vim.bo[draft].readonly)
press("q")

-- Opening a hidden draft from a browser must target the source window,
-- leaving the pinned, fixed-buffer sidebar intact.
local origin = api.nvim_get_current_win()
for _, shortcut in ipairs({ "<Space>e", "<Space>co" }) do
  vim.cmd.buffer(files[3].buf)
  press(shortcut)
  press("P")
  local sidebar = api.nvim_get_current_win()
  assert(sidebar ~= origin and vim.wo.winfixbuf)
  history()
  select_row(files[1].label)
  press("<CR>")
  assert(api.nvim_get_current_win() == origin and api.nvim_get_current_buf() == files[1].buf)
  assert(api.nvim_win_is_valid(sidebar) and vim.wo[sidebar].winfixbuf)
  press(shortcut)
end
vim.wo.winfixbuf = true
history()
select_row(files[2].label)
press("<CR>")
assert(api.nvim_get_current_win() ~= origin and api.nvim_get_current_buf() == files[2].buf)
assert(api.nvim_win_get_buf(origin) == files[1].buf and vim.wo[origin].winfixbuf)
vim.notify = notify
