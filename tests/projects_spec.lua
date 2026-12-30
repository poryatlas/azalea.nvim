local api, fn = vim.api, vim.fn
local recent = require("azalea.core.recent")
local first, second = vim.env.HOME .. "/first [x]", vim.env.HOME .. "/another"
local file = first .. "/note.txt"
for _, path in ipairs({ first, second }) do
  fn.mkdir(path .. "/.git", "p")
  fn.writefile({ path }, path .. "/note.txt")
end
local function press(keys)
  api.nvim_feedkeys(vim.keycode(keys), "mx", false)
  assert(vim.v.errmsg == "", vim.v.errmsg)
end
local function wait(test, msg)
  assert(vim.wait(1600, test, 10), msg .. " " .. vim.inspect(api.nvim_buf_get_lines(0, 0, 6, false)))
end
local function find(text)
  for i, line in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
    if line:find(text, 1, true) then
      return i
    end
  end
end
local function select_project(name)
  press("<Space>fp")
  wait(function()
    return vim.bo.filetype == "azalea_projects" and find(name)
  end, "recent project missing")
  api.nvim_win_set_cursor(0, { find(name), 0 })
end

vim.cmd.edit(fn.fnameescape(file))
press("<Space>ss")
local manual = fn.stdpath("state") .. "/azalea/sessions/" .. fn.sha256(first) .. ".vim"
assert(fn.filereadable(manual) == 1)
recent.visit(second)
recent.visit(first)
select_project("first [x]")
assert(find("another") and fn.line("$") == 2, "recent entries should be unique")
local picker = api.nvim_get_current_win()
press("<Space>fp")
assert(api.nvim_get_current_win() == picker, "duplicate project picker")
press("f")
wait(function()
  return vim.bo.filetype == "devon_prompt"
end, "missing filter")
press("iANOTHER<CR>")
-- A nested headless feed does not return to the TUI idle loop.
api.nvim_exec_autocmds("SafeState", {})
wait(function()
  return vim.bo.filetype == "azalea_projects" and find("another") and not find("first")
end, "live filter")
press("q")
assert(api.nvim_buf_get_name(0) == file)
local original = fn.getcwd()
assert(vim.uv.fs_utime(manual, 1000, 1000))
select_project("another")
press("<Space>ss")
assert(#api.nvim_list_wins() == 1 and api.nvim_buf_get_name(0) == file)
assert(fn.getftime(manual) > 1000, "picker changed the session root")
local first_buf = api.nvim_get_current_buf()
vim.cmd.argadd(fn.fnameescape(file))
vim.cmd.edit(fn.fnameescape(second .. "/note.txt"))
local other = api.nvim_get_current_buf()
vim.cmd.enew()
api.nvim_set_current_line("unsaved draft")
local draft = api.nvim_get_current_buf()
vim.cmd.edit(fn.fnameescape(file))
for _, action in ipairs({ "<CR>", "s" }) do
  select_project(action == "<CR>" and "another" or "first [x]")
  press(action)
  assert(vim.bo[draft].modified and api.nvim_buf_get_lines(draft, 0, -1, false)[1] == "unsaved draft")
  assert(fn.getcwd() == original and api.nvim_buf_get_name(0) == file and #api.nvim_list_wins() == 1)
  assert(vim.bo[other].buflisted and fn.argc() == 1, "rejected switch changed the buffer or argument list")
end
api.nvim_buf_delete(draft, { force = true })
select_project("another")
press("<CR>")
wait(function()
  return vim.bo.filetype == "azalea_project" and find("note.txt")
end, "project tree didn't open")
press("q")
assert(fn.getcwd() == second and fn.getcwd(-1, -1) == original)
assert(fn.argc() == 0, "old arguments would be serialized in the next session")
assert(not vim.bo[first_buf].buflisted and api.nvim_buf_is_loaded(first_buf))
assert(vim.bo[other].buflisted, "a hidden file in the selected project was lost")
vim.cmd.buffer(other)
require("azalea.config").options.sessions.auto_save = true
require("azalea.core.sessions").setup()
select_project("first [x]")
press("s")
assert(api.nvim_buf_get_name(0) == file and fn.getcwd() == first, "session selected by wrong root")
assert(vim.bo[first_buf].buflisted and not vim.bo[other].buflisted)
assert(api.nvim_buf_is_loaded(other) and api.nvim_buf_get_lines(other, 0, 1, false)[1] == second)
press("<Space>ss")
assert(not table.concat(fn.readfile(manual), "\n"):find("another/", 1, true), "foreign file entered session")
select_project("first [x]")
press("d")
wait(function()
  return find("another") and not find("first")
end, "remove failed")
press("q")
assert(fn.filereadable(manual) == 1 and fn.readfile(file)[1] == first)
local state = fn.stdpath("state") .. "/azalea/recent.json"
assert(vim.deep_equal(vim.json.decode(fn.readfile(state)[1]), { second }))
select_project("another")
assert(not find("first"))
press("<Esc>")
assert(#api.nvim_list_wins() == 1)

-- Opening a project in one split must leave the other split and its
-- shared arguments usable.
vim.cmd.argadd(fn.fnameescape(file))
vim.cmd.split()
select_project("another")
press("<CR>")
wait(function()
  return vim.bo.filetype == "azalea_project"
end, "project tree in split")
press("q")
assert(#api.nvim_list_wins() == 2 and #fn.win_findbuf(first_buf) == 1)
assert(vim.bo[first_buf].buflisted and fn.argc() == 1)
-- The first project's split must not qualify the empty second project
-- for an exit snapshot. Exercise the actual registered exit handler.
local prefix = fn.stdpath("state") .. "/azalea/sessions/" .. fn.sha256(second)
local auto = prefix .. ".auto.vim"
fn.writefile({ '" previous snapshot' }, auto)
assert(vim.uv.fs_utime(auto, 1000, 1000))
local function leave()
  local uis = api.nvim_list_uis
  api.nvim_list_uis = function()
    return { {} }
  end
  api.nvim_exec_autocmds("VimLeavePre", { group = "AzaleaSessions" })
  api.nvim_list_uis = uis
end
leave()
assert(fn.getftime(auto) == 1000 and fn.readfile(auto)[1] == '" previous snapshot', "foreign split overwrote snapshot")
vim.cmd.buffer(other)
leave()
assert(fn.getftime(auto) > 1000, "visible project file did not qualify for an exit snapshot")
vim.cmd.close()
vim.cmd.argadd(fn.fnameescape(second .. "/note.txt"))
select_project("another")
press("<CR>")
wait(function()
  return vim.bo.filetype == "azalea_project"
end, "project tree with mixed arguments")
press("q")
assert(fn.argc() == 2, "mixed-project arguments must survive an explicit switch")

local function open_second()
  select_project("another")
  press("<CR>")
  wait(function()
    return vim.bo.filetype == "azalea_project"
  end, "project tree for a new file")
  press("q")
end
vim.cmd.cd(fn.fnameescape(first))
vim.cmd.args("future.txt " .. fn.fnameescape(second .. "/later.txt"))
open_second()
assert(fn.argc() == 2, "mixed new files must survive an explicit switch")
vim.cmd.cd(fn.fnameescape(first))
vim.cmd.args("future.txt new_folder/future.txt")
open_second()
assert(fn.argc() == 0, "a new file from the old project leaked into the argument list")
vim.cmd.edit("note.txt")
vim.cmd.vsplit()
vim.cmd("tab split")
vim.cmd.tabprevious()
local sessionoptions = vim.o.sessionoptions
press("<Space>ss")
assert(vim.o.sessionoptions == sessionoptions and fn.getcwd(-1, -1) == first and fn.getcwd() == second)
local script = fn.readfile(prefix .. ".vim")
assert(not table.concat(script, "\n"):find("future.txt", 1, true), "old argument entered saved session")
-- Earlier snapshots can omit all directory commands. When opened from
-- :lcd first, both windows inherit that local directory independently.
script = vim.tbl_filter(function(line)
  return not line:match("^%s*[lt]?cd%s+")
end, script)
assert(fn.writefile(script, prefix .. ".vim") == 0)
vim.cmd.tabonly()
vim.cmd.only()
vim.cmd.cd(fn.fnameescape(original))
vim.cmd.lcd(fn.fnameescape(first))
vim.cmd.enew()
select_project("another")
press("s")
assert(#api.nvim_list_wins() == 3 and #api.nvim_list_tabpages() == 2)
for _, win in ipairs(api.nvim_list_wins()) do
  local tab = api.nvim_tabpage_get_number(api.nvim_win_get_tabpage(win))
  assert(fn.getcwd(win, tab) == second, "restored split inherited the old working directory")
end
press("<Space>ss")
script = fn.readfile(prefix .. ".vim")
assert(not table.concat(script, "\n"):find("first", 1, true), "old cwd entered the next session")
vim.cmd.tabonly()
vim.cmd.only()
vim.cmd.cd(fn.fnameescape(original))
assert(vim.uv.fs_rename(first, first .. ".moved"))
vim.cmd.enew()
select_project("another")
press("s")
assert(fn.getcwd() == second and api.nvim_buf_get_name(0) == second .. "/note.txt", "session depended on old cwd")

-- A failure after the native session prologue must not leak its temporary state.
table.insert(script, 5, 'throw "broken snapshot"')
fn.writefile(script, prefix .. ".vim")
vim.go.scrolloff, vim.go.sidescrolloff = 4, 7
vim.wo[0][0].scrolloff, vim.wo[0][0].sidescrolloff = 2, -1
vim.v.this_session = manual
local notify, failed = vim.notify
vim.notify = function(message, level)
  failed = level == vim.log.levels.ERROR and message:find("broken snapshot", 1, true)
end
press("<Space>sl")
vim.notify = notify
assert(failed and not vim.g.SessionLoad and vim.v.this_session == manual)
assert(
  vim.go.scrolloff == 4
    and vim.go.sidescrolloff == 7
    and vim.wo[0][0].scrolloff == 2
    and vim.wo[0][0].sidescrolloff == -1
)
