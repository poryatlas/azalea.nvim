local api, fn = vim.api, vim.fn
local root = vim.env.HOME .. "/workspace [a]"
local cpp, header = root .. "/src/net/io.cpp", root .. "/include/net/io.hpp"
local function write(path, line)
  fn.mkdir(vim.fs.dirname(path), "p")
  assert(fn.writefile({ line or "int f();" }, path) == 0)
end
fn.mkdir(root .. "/.git", "p")
write(cpp)
write(header)
write(root .. "/different/io.h")
local counterpart = require("azalea.lang.counterpart")
assert(vim.deep_equal(counterpart.candidates(cpp), { header }))
assert(vim.deep_equal(counterpart.candidates(header), { cpp }))
assert(#counterpart.candidates(root .. "/unknown.lua") == 0)
-- A package prefix is common in libraries using #include <lib/name.h>.
-- An unrelated source with the same basename must not become a candidate.
local packaged = root .. "/include/lib/math.hpp"
local implementation = root .. "/src/math.cc"
write(packaged)
write(implementation, '#include "other.h"')
assert(#counterpart.candidates(packaged) == 0 and #counterpart.candidates(implementation) == 0)
write(implementation, "# include <lib/math.hpp>")
assert(vim.deep_equal(counterpart.candidates(implementation), { packaged }))
assert(vim.deep_equal(counterpart.candidates(packaged), { implementation }))
write(implementation, '#include "../math.hpp"')
write(root .. "/math.hpp")
assert(#counterpart.candidates(implementation) == 0)
assert(fn.writefile({ string.rep(" ", 8192), '#include "lib/math.hpp"' }, implementation) == 0)
assert(#counterpart.candidates(packaged) == 0)
local function press(keys)
  api.nvim_feedkeys(vim.keycode(keys), "mx", false)
  assert(vim.v.errmsg == "", vim.v.errmsg)
end

-- Use controlled replies for unsupported, delayed and successful requests.
vim.lsp.enable("clangd", false)
vim.lsp.enable("ccls", false)
vim.cmd.edit(fn.fnameescape(cpp))
local clients, fake, reply = vim.lsp.get_clients
vim.lsp.get_clients = function(opts)
  if opts and opts.name == "clangd" then
    return fake and { fake } or {}
  end
  return clients(opts)
end
press("<Space>ch")
assert(api.nvim_buf_get_name(0) == header)
fake = {
  id = 802,
  request = function(_, method, params, callback)
    assert(method == "textDocument/switchSourceHeader" and params.uri == vim.uri_from_fname(header))
    reply = callback
    return true, 123
  end,
  cancel_request = function() end,
}
press("<Space>ch")
vim.cmd.enew()
reply(nil, vim.uri_from_fname(cpp))
assert(fn.bufname() == "")
vim.cmd.edit(fn.fnameescape(header))
-- Leaving and returning to the source, starting to type, or detaching
-- clangd invalidates both the reply and the delayed filesystem lookup.
local cancelled
fake.cancel_request = function(_, id)
  cancelled = id
end
for _, interrupt in ipairs({
  function()
    vim.cmd.split()
    vim.cmd.close()
  end,
  function()
    press("i<Esc>")
  end,
  function()
    press(":<Esc>")
  end,
  function()
    api.nvim_exec_autocmds("LspDetach", { buffer = 0, data = { client_id = fake.id } })
  end,
}) do
  cancelled = nil
  press("<Space>ch")
  interrupt()
  assert(cancelled == 123)
  reply(nil, vim.uri_from_fname(cpp))
  assert(api.nvim_buf_get_name(0) == header)
end
press("<Space>ch")
api.nvim_buf_set_lines(0, 0, 1, false, { "int unsaved();" })
reply(nil, vim.uri_from_fname(cpp))
assert(api.nvim_buf_get_name(0) == header and fn.getline(1) == "int unsaved();")
vim.cmd("edit!")
press("<Space>ch")
local special = root .. "/different/implementation.cc"
write(special)
reply(nil, vim.uri_from_fname(special))
assert(api.nvim_buf_get_name(0) == special)
vim.cmd.edit(fn.fnameescape(header))
press("<Space>ch")
reply({ message = "unavailable" })
assert(api.nvim_buf_get_name(0) == cpp)
vim.cmd.edit(fn.fnameescape(header))
cancelled = nil
press("<Space>ch")
assert(
  vim.wait(2000, function()
    return cancelled == 123 and api.nvim_buf_get_name(0) == cpp
  end),
  "slow clangd did not fall back to the mirrored source"
)
reply(nil, vim.uri_from_fname(special))
assert(api.nvim_buf_get_name(0) == cpp, "late clangd reply replaced the fallback")
fake = nil
local local_header = root .. "/src/net/io.h"
write(local_header)
press("<Space>ch")
assert(vim.wait(1000, function()
  return vim.bo.filetype == "azalea_relations" and fn.getline(1):find("io.h", 1, true)
end))
press("q")
assert(api.nvim_buf_get_name(0) == cpp)
press("<Space>ch")
assert(vim.wait(1000, function()
  return fn.getline(1):find("io.h", 1, true)
end))
press("<CR>")
assert(api.nvim_buf_get_name(0) == local_header)
vim.lsp.get_clients = clients

local guide = require("azalea.ui.shortcuts")
local minimal = guide.entries("minimal")
assert(
  #minimal > 5 and #minimal < #guide.entries("standard") and #guide.entries("standard") < #guide.entries("extended")
)
assert(fn.maparg("-", "n") == "" and fn.maparg("<C-h>", "n") == "")
vim.bo.filetype = "lua"
assert(fn.maparg("<Space>ch", "n") == "")
vim.bo.filetype = "cpp"
vim.keymap.set("n", "<Space>ch", "<Nop>", { buffer = 0, desc = "Custom" })
vim.bo.filetype = "lua"
assert(fn.maparg("<Space>ch", "n", false, true).desc == "Custom")
assert(fn.maparg("<Space>fj", "n", false, true).desc == "Find jumps")
assert(fn.maparg("<Space>fo", "n", false, true).desc == "Find recent files")
assert(fn.maparg("<Space>fm", "n", false, true).desc == "Find marks")

-- Selection must not use a yank, write ShaDa or create a shell command from user input.
vim.cmd.edit(fn.fnameescape(root .. "/search.txt"))
api.nvim_buf_set_lines(0, 0, -1, false, { "array[index]", "arrayi", "word" })
local fzf = require("fzf-lua")
local actions = require("fzf-lua.actions")
local live, act, select = fzf.live_grep, actions.act, vim.ui.select
local opts, items
fzf.live_grep = function(o)
  opts = o
end
actions.act = function() end
fn.setreg('"', "keep")
press("gg0v$<Space>fg")
assert(opts.search == "array[index]" and opts.cmd:find("--fixed-strings", 1, true), vim.inspect(opts))
assert(fn.getreg('"') == "keep" and opts.cwd == root)
opts.fn_selected({}, opts)
opts.actions["alt-r"].fn({}, { last_query = "word.*" })
assert(opts.search == "word.*" and not opts.cmd:find("--fixed-strings", 1, true))
opts.last_query = "word.*"
opts.fn_selected({}, opts)
press("G0<Space>fw")
assert(opts.search == "word" and opts.no_esc and opts.cmd:find("--fixed-strings", 1, true))
press("<Space>fg")
assert(opts.search == "" and opts.prompt == "Regex> ")
vim.ui.select = function(list, _, cb)
  items = list
  cb(list[2])
end
press("<Space>fh")
assert(#items == 2 and items[1].query == "word.*" and opts.search == "array[index]")
assert(opts.cmd:find("--fixed-strings", 1, true))
local other = vim.env.HOME .. "/other"
fn.mkdir(other .. "/.git", "p")
vim.cmd.edit(fn.fnameescape(other .. "/second.txt"))
press("<Space>fg")
opts.last_query = "elsewhere"
opts.fn_selected({}, opts)
press("<Space>fh")
assert(#items == 1 and items[1].query == "elsewhere")
fzf.live_grep, actions.act, vim.ui.select = live, act, select

-- Exercise the real rg/fzf pipeline, including the query passed back on exit.
vim.cmd.edit(fn.fnameescape(root .. "/search.txt"))
write(root .. "/literal.txt", "array[index]")
write(root .. "/regex.txt", "arrayi")
local function results(needle, previous)
  local rendered
  assert(
    vim.wait(4000, function()
      if vim.bo.buftype ~= "terminal" or vim.b.terminal_job_id == previous then
        return false
      end
      rendered = table.concat(api.nvim_buf_get_lines(0, 0, -1, false), "\n")
      return rendered:find(needle, 1, true) ~= nil
    end, 10),
    rendered or "fzf never opened"
  )
  return vim.b.terminal_job_id, rendered
end
local origin = api.nvim_get_current_win()
require("azalea.search").open("array[index]", true)
local channel, rendered = results("literal.txt")
assert(not rendered:find("regex.txt", 1, true), rendered)
fn.chansend(channel, "\027r")
local second = results("regex.txt", channel)
fn.chansend(second, "\r")
assert(vim.wait(3000, function()
  return api.nvim_get_current_win() == origin and fn.expand("%:t") == "regex.txt"
end))
vim.ui.select = function(list, _, cb)
  items = list
  cb(nil)
end
press("<Space>fh")
vim.ui.select = select
assert(items[1].query == "array[index]" and items[1].literal == false, vim.inspect(items))

-- Drive the actual fzf actions on a project with overlapping hits. Filtering
-- a file type must not bypass .gitignore, include dotfiles or cross directories.
local folder = root .. "/network [1]"
local needle = "status[ok]"
write(root .. "/.gitignore", "skip.cpp")
write(root .. "/outside.cpp", needle)
write(folder .. "/inside.cpp", needle)
write(folder .. "/header.hpp", needle)
write(folder .. "/notes.txt", needle)
write(folder .. "/.dot.cpp", needle)
write(folder .. "/skip.cpp", needle)
write(folder .. "/regex.cpp", "statuso")
vim.cmd.edit(fn.fnameescape(folder .. "/notes.txt"))
local search = require("azalea.search")
local function action(key, match)
  fn.chansend(channel, "\027" .. key)
  channel, rendered = results(match, channel)
end
search.open(needle, true)
channel = results("outside.cpp")
fn.chansend(channel, "\007")
vim.wait(80)
assert(vim.b.terminal_job_id == channel, "Ctrl-G switched away from the live query")
action("d", "inside.cpp")
assert(not rendered:find("outside.cpp", 1, true), rendered)

local input = vim.ui.input
vim.ui.input = function(options, callback)
  vim.defer_fn(function()
    api.nvim_input("*.cpp *.hpp<CR>")
  end, 30)
  input(options, callback)
end
action("t", "header.hpp")
vim.ui.input = input
for _, excluded in ipairs({ "notes.txt", "skip.cpp", ".dot.cpp", "regex.cpp" }) do
  assert(not rendered:find(excluded, 1, true), rendered)
end
action("h", ".dot.cpp")
assert(not rendered:find("skip.cpp", 1, true), rendered)
action("i", "skip.cpp")
action("r", "regex.cpp")
action("r", "inside.cpp")
assert(not rendered:find("regex.cpp", 1, true), rendered)
fn.chansend(channel, "\027x")
assert(
  vim.wait(3000, function()
    return vim.bo.filetype == "grug-far"
  end),
  fn.execute("messages")
)
assert(fn.getcwd() == folder, fn.getcwd())
local gf = require("grug-far")
local preview = gf.get_instance(api.nvim_get_current_buf())
assert(
  vim.wait(4000, function()
    local data = preview:get_status_info()
    return data.status ~= "progress" and data.stats and data.stats.matches == 4 and data.stats.files == 4
  end),
  vim.inspect(preview:get_status_info()) .. vim.inspect(fn.getline(1, "$"))
)
assert(preview:get_status_info().inputs.search == needle)
assert(fn.readfile(folder .. "/inside.cpp")[1] == needle)
preview:close()

-- Restoring the query must retain all filters and resolve in the same folder.
vim.ui.select = function(list, options, cb)
  local latest = list[1]
  assert(list[2].query ~= needle, "intermediate filter changes filled the search history")
  assert(
    latest.dir == folder and latest.patterns == "*.cpp *.hpp" and latest.literal and latest.hidden and latest.ignored
  )
  assert(options.format_item(latest):find("network [1]", 1, true))
  cb(latest)
end
press("<Space>fh")
vim.ui.select = select
channel, rendered = results("skip.cpp")
assert(not rendered:find("outside.cpp", 1, true) and not rendered:find("notes.txt", 1, true), rendered)
fn.setqflist({ { filename = cpp, lnum = 1, text = "previous" } })
local old_id = fn.getqflist({ id = 0 }).id
fn.chansend(channel, "\027q")
assert(vim.wait(3000, function()
  return vim.bo.filetype == "qf" and fn.getqflist({ id = 0 }).id ~= old_id
end))
local hits = fn.getqflist()
assert(#hits == 1 and vim.fs.dirname(api.nvim_buf_get_name(hits[1].bufnr)) == folder, vim.inspect(hits))
vim.cmd("silent colder")
assert(fn.getqflist({ id = 0 }).id == old_id)
vim.cmd.cclose()

-- A removed directory must never cause a saved search or its replacement
-- preview to run against the whole project.
local warning, notify = nil, vim.notify
vim.notify = function(message)
  warning = message
end
vim.ui.select = function(list, _, cb)
  assert(list[1].dir == folder)
  assert(vim.uv.fs_rename(folder, folder .. ".moved"))
  cb(list[1])
  assert(warning and warning:find(folder, 1, true), vim.inspect(warning))
  warning = nil
  search.replace(list[1])
  assert(warning and warning:find(folder, 1, true), vim.inspect(warning))
  assert(vim.uv.fs_rename(folder .. ".moved", folder))
end
press("<Space>fh")
vim.ui.select, vim.notify = select, notify
assert(api.nvim_get_current_win() == origin)

-- Tree-initiated searches accept literal directories and reset old filters.
search.directory(folder, root)
channel = results("Regex> ")
fn.chansend(channel, "status")
channel, rendered = results("notes.txt")
assert(not rendered:find("outside.cpp", 1, true) and not rendered:find("skip.cpp", 1, true), rendered)
action("d", "outside.cpp")
fn.chansend(channel, "\027")
assert(vim.wait(3000, function()
  return api.nvim_get_current_win() == origin
end))

-- A literal newline is part of the query, never the next fzf action.
-- The first line alone would also match the other files in this folder.
local multiline = folder .. "/multiline.txt"
local lines = { needle, "  {" }
assert(fn.writefile(lines, multiline) == 0)
vim.cmd.edit(fn.fnameescape(multiline))
press("ggVj<Space>fg")
channel = results("multiline.txt")
action("d", "multiline.txt")
assert(not rendered:find("inside.cpp", 1, true), rendered)
fn.chansend(channel, "\027x")
assert(
  vim.wait(3000, function()
    return vim.bo.filetype == "grug-far"
  end),
  fn.execute("messages")
)
preview = gf.get_instance(api.nvim_get_current_buf())
assert(
  vim.wait(4000, function()
    local info = preview:get_status_info()
    return info.status == "success" and info.stats.matches == 1 and info.stats.files == 1
  end),
  vim.inspect(preview:get_status_info())
)
assert(preview:get_status_info().inputs.search == table.concat(lines, "\n") and fn.getcwd() == folder)
preview:close()
assert(vim.deep_equal(fn.readfile(multiline), lines))
vim.ui.select = function(list, _, cb)
  assert(list[1].literal and list[1].dir == folder and list[1].query == table.concat(lines, "\n"))
  cb(nil)
end
press("<Space>fh")
vim.ui.select = select

-- Each multiline hit must be a single result at its actual starting column.
local start = folder .. "/start.txt"
assert(fn.writefile({ "line", "prefix START", "  NEXT suffix" }, start) == 0)
local query = "START\n  NEXT"
search.open(query, true)
channel = results("start.txt")
fn.chansend(channel, "\027a\027q")
assert(vim.wait(3000, function()
  return vim.bo.filetype == "qf"
end))
hits = fn.getqflist()
assert(#hits == 1 and hits[1].lnum == 2 and hits[1].col == 8, vim.inspect(hits))
vim.cmd.cclose()
old_id = fn.getqflist({ id = 0 }).id
search.open(query, true)
channel = results("start.txt")
fn.chansend(channel, "\r")
assert(vim.wait(3000, function()
  return api.nvim_buf_get_name(0) == start and fn.line(".") == 2 and fn.col(".") == 8
end))
search.open(needle, true)
channel = results("outside.cpp")
fn.chansend(channel, "\027a\r")
assert(vim.wait(3000, function()
  return vim.bo.buftype ~= "terminal"
end))
assert(fn.getqflist({ id = 0 }).id == old_id and fn.getline(1) == needle)

press("<Space>fr")
assert(vim.bo.filetype == "grug-far" and fn.getcwd() == root)
local fresh = gf.get_instance(api.nvim_get_current_buf())
local ready
fresh:when_ready(function()
  ready = true
end)
assert(vim.wait(1000, function()
  return ready
end))
fresh:close()
assert(api.nvim_get_current_win() == origin)
