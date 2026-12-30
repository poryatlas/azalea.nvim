local api, fn = vim.api, vim.fn
local browser = require("azalea.browser")
local options = require("azalea.config").options.browser

local function press(sequence)
  api.nvim_feedkeys(vim.keycode(sequence), "mx", false)
  assert(vim.v.errmsg == "", vim.v.errmsg)
end

local function wait(predicate, message)
  assert(vim.wait(1500, predicate, 5), message .. ": " .. vim.inspect(api.nvim_buf_get_lines(0, 0, 15, false)))
  assert(vim.v.errmsg == "", vim.v.errmsg)
end

local function row(text, win)
  local buf = win and api.nvim_win_get_buf(win) or 0
  for i, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if line:find(text, 1, true) then
      return i
    end
  end
end

local project = fn.tempname()
fn.mkdir(project .. "/.git", "p")
fn.mkdir(project .. "/src", "p")
local path = project .. "/src/new file%.lua"
local source =
  { "local function outer()", "  local function inner()", "  end", "end", "local function next_fn()", "end" }
fn.writefile(source, path)
vim.cmd.edit(project .. "/README")
local origin = api.nvim_get_current_win()
press("<Space>e")
wait(function()
  return row("src/")
end, "project directory missing")
assert(vim.bo.filetype == "azalea_project" and api.nvim_win_get_config(0).relative ~= "")
assert(not vim.bo.modifiable and not row("new file"), "project must be read-only and expand lazily")
api.nvim_win_set_cursor(0, { row("src/"), 0 })
press("l")
wait(function()
  return row("new file")
end, "expanded directory missing file")
api.nvim_win_set_cursor(0, { row("new file"), 0 })
press("p")
wait(function()
  for _, win in ipairs(api.nvim_list_wins()) do
    if win ~= origin and row("local function outer", win) then
      return true
    end
  end
end, "missing file preview")
assert(vim.bo.filetype == "azalea_project" and fn.bufloaded(path) == 0)
press("p")
wait(function()
  return fn.getline("."):find("new file", 1, true)
end, "lost selection after preview")
press("P")
wait(function()
  return fn.getline("."):find("new file", 1, true)
end, "lost project selection when pinning")
assert(api.nvim_win_get_config(0).relative == "")
press("<CR>")
assert(api.nvim_get_current_win() == origin and api.nvim_buf_get_name(0) == path)
assert(#api.nvim_list_wins() == 2, "pinned project tree closed on edit")
press("<Space>e")
assert(#api.nvim_list_wins() == 1)
local symbols = require("azalea.browser.symbols")
local read, reads = symbols.read, 0
symbols.read = function(...)
  reads = reads + 1
  return read(...)
end
press("<Space>co")
wait(function()
  return row("inner")
end, "Tree-sitter outline missing the nested function")
assert(vim.bo.filetype == "azalea_outline" and not vim.bo.modifiable)
api.nvim_win_set_cursor(0, { row("outer"), 0 })
press("h")
wait(function()
  return not row("inner")
end, "outline did not collapse")
press("a")
assert(row("outer") and not row("inner"), "showing all symbols reopened a folded branch")
press("a")
press("P")
wait(function()
  return row("outer") and not row("inner")
end, "outline collapse lost when pinned")
press("<Tab>")
wait(function()
  return fn.getline("."):find("new file", 1, true)
end, "shared sidebar lost file selection")
press("<Tab>")
wait(function()
  return row("outer") and not row("inner")
end, "shared sidebar lost collapsed branch")
assert(reads == 1, "pinning or switching repeated the unchanged symbol query")
press("r")
wait(function()
  return reads == 2 and row("outer") and not row("inner")
end, "manual refresh must bypass the cache and preserve folds")
local outline = api.nvim_get_current_win()
api.nvim_set_current_win(origin)
local function move(n)
  api.nvim_win_set_cursor(origin, { n, 0 })
  api.nvim_exec_autocmds("CursorMoved", { buffer = 0 })
end
local function selected(text)
  return row(text, outline) == api.nvim_win_get_cursor(outline)[1]
end
move(5)
wait(function()
  return selected("next_fn")
end, "not following active symbol")
move(2)
wait(function()
  return selected("outer") and not row("inner", outline)
end, "gentle follow expanded a manually closed branch")
options.follow = "full"
move(2)
wait(function()
  return selected("inner")
end, "full follow did not reveal nested symbol")
options.follow = "gentle"
local restore = browser.before_save()
assert(#api.nvim_list_wins() == 1, "sidebar leaked into session")
restore()
assert(api.nvim_get_current_win() == origin and #api.nvim_list_wins() == 2)
press("<Space>ss")
assert(api.nvim_get_current_win() == origin and #api.nvim_list_wins() == 2, "save closed a pinned sidebar")
local file = fn.stdpath("state") .. "/azalea/sessions/" .. fn.sha256(project) .. ".vim"
local session = table.concat(fn.readfile(file), "\n")
assert(not session:find("azalea_outline", 1, true) and not session:find("azalea_project", 1, true))
options.layout = "stacked"
press("<Space>e")
press("P")
assert(#api.nvim_list_wins() == 3 and fn.winlayout()[2][1][1] == "col", "expected stacked sidebar")
press("<Space>sl")
assert(#api.nvim_list_wins() == 1 and api.nvim_buf_get_name(0) == path, "session restored a sidebar or blank split")
origin = api.nvim_get_current_win()
options.layout = "shared"

-- At SSH sizes the preview must include the selected line in the visible
-- portion of the pane. Reopening must restore the symbol without a reparse.
local columns, lines = vim.o.columns, vim.o.lines
vim.o.columns, vim.o.lines = 40, 12
press("<Space>co")
wait(function()
  return row("next_fn")
end, "missing outline on a narrow screen")
local count_before = reads
api.nvim_win_set_cursor(0, { row("next_fn"), 0 })
press("p")
wait(function()
  for _, win in ipairs(api.nvim_list_wins()) do
    if win ~= origin and win ~= api.nvim_get_current_win() then
      local target = row("local function next_fn", win)
      return target and target <= api.nvim_win_get_height(win)
    end
  end
end, "narrow preview hid the target")
press("p")
press("q")
press("<Space>co")
wait(function()
  return fn.getline("."):find("next_fn", 1, true)
end, "narrow preview lost selection")
assert(reads == count_before, "preview or reopening queried unchanged symbols")
press("q")
vim.o.columns, vim.o.lines = columns, lines
api.nvim_buf_set_lines(0, -1, -1, false, { "local function added() end" })
press("<Space>co")
wait(function()
  return row("added")
end, "reopened outline used stale symbols")
assert(reads == count_before + 1)
press("q")
api.nvim_buf_set_lines(0, -2, -1, false, {})
symbols.read = read

-- Search in a specific folder from the project tree without changing cwd.
local search, cwd = require("azalea.search"), fn.getcwd()
local directory, scope = search.directory
search.directory = function(dir, root)
  scope = { dir, root }
end
press("<Space>e")
wait(function()
  return row("src/")
end, "missing source directory")
api.nvim_win_set_cursor(0, { row("src/"), 0 })
press("g/")
search.directory = directory
assert(
  vim.deep_equal(scope, { project .. "/src", project }) and fn.getcwd() == cwd and api.nvim_get_current_win() == origin
)

-- Late replies should neither open a window nor overwrite a newer tree.
local get_clients = vim.lsp.get_clients
local reply, cancelled
local queries = 0
local client = {
  offset_encoding = "utf-16",
  request = function(_, _, _, cb)
    queries = queries + 1
    reply = cb
    return true, 29
  end,
  cancel_request = function(_, id)
    cancelled = id
  end,
}
vim.lsp.get_clients = function(opts)
  if opts and opts.method == "textDocument/documentSymbol" then
    return { client }
  end
  return get_clients(opts)
end
options.sources.lua = "lsp"
press("<Space>co")
assert(reply)
press("q")
assert(cancelled == 29)
reply(nil, {})
press("<Space>co")
reply(nil, {})
wait(function()
  return row("next_fn")
end, "missing Tree-sitter fallback after empty LSP reply")
api.nvim_win_set_cursor(0, { row("next_fn"), 0 })
press("<CR>")
assert(api.nvim_get_current_win() == origin and fn.line(".") == 5)
local function symbol(name, kind, line)
  return {
    name = name,
    kind = kind,
    range = { start = { line = line, character = 0 }, ["end"] = {
      line = line,
      character = 1,
    } },
  }
end
local model = { symbol("field", 8, 0), symbol("method", 6, 1) }
press("<Space>co")
reply(nil, model)
wait(function()
  return row("method") and not row("field")
end, "LSP compact filter")
local count = queries
press("a")
wait(function()
  return row("field") and row("method")
end, "LSP full filter")
assert(queries == count, "display change re-queried the server")
press("a")
press("q")
options.kinds.lua = { "Field" }
press("<Space>co")
reply(nil, model)
wait(function()
  return row("field") and not row("method")
end, "per-language filter")
press("q")
options.kinds.lua = { "Struct" }
press("<Space>co")
reply(nil, model)
wait(function()
  return row("Press a")
end, "empty compact outline did not explain how to see all symbols")
count = queries
press("a")
wait(function()
  return row("field") and row("method")
end, "could not switch from an empty compact outline")
assert(queries == count)
vim.lsp.get_clients = get_clients
options.kinds.lua = nil
options.sources.lua = nil
browser.close()
assert(#api.nvim_list_wins() == 1)

-- Pinned outlines must not carry collapsed branches into another file, or
-- automatically parse a large file or a :AzaleaPlainRead target.
local sibling, large = project .. "/other.lua", project .. "/large.lua"
fn.writefile({ "local function outer()", "  local function sibling() end", "end" }, sibling)
fn.writefile({ "local function enormous() end", "", "" }, large)
press("<Space>coP")
outline = api.nvim_get_current_win()
wait(function()
  return row("inner")
end, "missing pinned outline")
api.nvim_win_set_cursor(0, { row("outer"), 0 })
press("h")
wait(function()
  return not row("inner")
end, "missing initial fold")
api.nvim_set_current_win(origin)
options.follow = "full"
vim.cmd.edit(sibling)
move(2)
wait(function()
  return selected("sibling")
end, "a different file inherited a closed branch")
options.follow = "gentle"
local limits = require("azalea.config").options.largefile
local max_lines = limits.max_lines
limits.max_lines = 3
reads = 0
symbols.read = function(...)
  reads = reads + 1
  return read(...)
end
vim.cmd.edit(large)
limits.max_lines = max_lines
assert(vim.b.azalea_largefile)
wait(function()
  return row("Large file", outline)
end, "pinned outline did not defer a large file")
local reopen = browser.before_save()
reopen()
outline = fn.win_getid(fn.winnr("#"))
wait(function()
  return row("Large file", outline)
end, "restoring the sidebar after saving a session triggered a large file read")
assert(reads == 0)
api.nvim_set_current_win(outline)
press("r")
wait(function()
  return row("enormous")
end, "explicit refresh should load large-file symbols")
assert(reads == 1)
api.nvim_set_current_win(origin)
vim.cmd.AzaleaPlainRead(sibling)
wait(function()
  return row("Plain read", outline)
end, "plain read did not disable the pinned outline")
assert(reads == 1)
vim.cmd.edit()
wait(function()
  return row("sibling", outline)
end, "normal reading failed to restore the outline")
local before_plain = reads
vim.cmd.AzaleaPlainRead()
wait(function()
  return row("Plain read", outline)
end, "reloading the same buffer in plain mode retained stale symbols")
assert(reads == before_plain)
symbols.read = read

-- A pinned sidebar outlives its original split. It should return to a
-- remaining editor and stay usable even if the last source is wiped.
local old = api.nvim_get_current_buf()
api.nvim_set_current_win(outline)
api.nvim_win_close(origin, true)
api.nvim_buf_delete(old, { force = true })
press("r")
wait(function()
  return row("Source buffer closed")
end, "wiped source did not clear the outline")
press("<Tab>")
assert(vim.bo.filetype == "azalea_project" and #api.nvim_list_wins() == 2)
browser.close()
vim.cmd.edit(sibling)
origin = api.nvim_get_current_win()
vim.cmd.vsplit()
local split = api.nvim_get_current_win()
press("<Space>eP")
wait(function()
  return row("large.lua")
end, "missing pinned project tree")
api.nvim_win_set_cursor(0, { row("large.lua"), 0 })
api.nvim_win_close(split, true)
assert(require("azalea.browser.views").source_window() == origin)
press("<CR>")
assert(api.nvim_get_current_win() == origin and api.nvim_buf_get_name(0) == large)
browser.close()
vim.cmd.vsplit(sibling)
split = api.nvim_get_current_win()
press("<Space>coP")
wait(function()
  return row("sibling")
end, "missing outline for the second split")
api.nvim_win_set_cursor(0, { row("sibling"), 0 })
api.nvim_win_close(split, true)
press("<CR>")
assert(api.nvim_buf_get_name(0) == sibling and fn.line(".") == 2, "jump targeted a different split's file")
browser.close()
