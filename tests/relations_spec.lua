-- Real Devon windows, controlled language-server replies. Neither an installed
-- compiler nor any background indexing is required to test request ordering.
local api = vim.api
local function wait(test, msg)
  assert(vim.wait(2000, test, 5), msg)
end

local function keys(seq)
  api.nvim_feedkeys(vim.keycode(seq), "mx", false)
end

local function text(buf)
  return table.concat(api.nvim_buf_get_lines(buf or 0, 0, -1, false), "\n")
end

local function win_with(ft)
  for _, win in ipairs(api.nvim_list_wins()) do
    if vim.bo[api.nvim_win_get_buf(win)].filetype == ft then
      return win
    end
  end
end

local function row(num, name, path)
  local range = { start = { line = num - 1, character = 4 }, ["end"] = { line = num - 1, character = 5 } }
  return { uri = vim.uri_from_fname(path), range = range, selectionRange = range, name = name, kind = 12 }
end

local base = vim.fn.tempname()
vim.fn.mkdir(base, "p")
local source, other = base .. "/source.txt", base .. "/target sample.txt"
local huge = base .. "/long.txt"
vim.fn.writefile({ "int A() {", "    return B();", "}", "int B() {", "    return A();", "}" }, source)
vim.fn.writefile({ "first", "int external();", "值😀 B" }, other)
vim.fn.writefile({ "first", string.rep("x", 1024 * 1024), "third" }, huge)
vim.cmd.edit(source)
local origin, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
local a, b, target = row(1, "A", source), row(4, "B", source), row(2, "external", other)

local supports_definition = true
local client = { id = 730005, offset_encoding = "utf-16" }
local requests, cancelled = {}, {}
function client:request(method, params, cb, request_buf)
  assert(request_buf == buf)
  requests[#requests + 1] = { method = method, params = params, callback = cb }
  return true, #requests
end
function client:cancel_request(id)
  cancelled[id] = true
end
local function reply(method, data)
  local id = #requests
  local request = assert(requests[id], "request expected")
  assert(request.method == method, request.method)
  request.callback(nil, data, { request_id = id })
end

local function exercise()
  local history = vim.fn.getjumplist()
  keys("<leader>cu")
  reply("textDocument/prepareCallHierarchy", { a })
  wait(function()
    return #requests == 2
  end, "first level missing")
  assert(requests[2].params.item.name == "A")
  reply("callHierarchy/outgoingCalls", { { to = b } })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and vim.fn.line("$") == 2
  end, "missing call tree")
  assert(#requests == 2 and not win_with("azalea_snippet"))
  keys("jl")
  wait(function()
    return #requests == 3
  end, "explicit expansion missing")
  assert(requests[3].params.item.name == "B")
  reply("callHierarchy/outgoingCalls", { { to = a } })
  wait(function()
    return text():find("recursive")
  end, "unbounded recursion")
  local function preview_visible()
    local win = win_with("azalea_snippet")
    return win and win ~= api.nvim_get_current_win() and text(api.nvim_win_get_buf(win)):find("int B")
  end
  keys("p")
  wait(preview_visible, "missing preview")
  keys("p")
  assert(not win_with("azalea_snippet"))
  keys("p")
  wait(preview_visible, "preview did not reopen")
  keys("<CR>")
  assert(api.nvim_get_current_win() == origin and vim.fn.line(".") == 4)
  assert(not vim.deep_equal(history, vim.fn.getjumplist()), "confirmed jump was not recorded")
  keys("<leader>cl")
  wait(function()
    return vim.fn.line(".") == 2 and text():find("recursive")
  end, "resume lost the selected branch")
  keys("q")
  assert(#requests == 3 and api.nvim_get_current_win() == origin)
  keys("<leader>ci")
  reply("textDocument/prepareCallHierarchy", { b })
  wait(function()
    return #requests == 5 and vim.bo.filetype == "azalea_relations" and text():find("B")
  end, "incoming query missing")
  keys("h")
  assert(cancelled[5], "collapsing did not cancel LSP")
  keys("l")
  wait(function()
    return #requests == 6
  end, "reopening branch did not retry")
  requests[5].callback(nil, { { from = a } }, { request_id = 5 })
  keys("<Esc>")
  assert(cancelled[6], "closing did not cancel LSP")
  reply("callHierarchy/incomingCalls", { { from = a } })
  assert(not win_with("azalea_relations"))

  history = vim.fn.getjumplist()
  keys("<leader>cp")
  reply(
    "textDocument/definition",
    { targetUri = target.uri, targetSelectionRange = target.range, targetRange = target.range }
  )
  wait(function()
    local win = win_with("azalea_definition")
    return win and text(api.nvim_win_get_buf(win)):find("external")
  end, "definition not displayed")
  assert(api.nvim_get_current_win() == origin and vim.fn.bufloaded(other) == 0)
  keys("<leader>cp")
  local scheduled = false
  vim.schedule(function()
    scheduled = true
  end)
  wait(function()
    return scheduled
  end, "preview did not settle")
  assert(vim.bo.filetype == "azalea_definition" and not vim.bo.modifiable)
  keys("<Esc>")
  assert(api.nvim_get_current_win() == origin and vim.deep_equal(history, vim.fn.getjumplist()))
  keys("<leader>cp")
  keys("<Esc>")
  wait(function()
    return cancelled[#requests]
  end, "Escape did not cancel lookup")
  reply("textDocument/definition", target)
  assert(not win_with("azalea_definition"))
  keys("<leader>cr")
  reply("textDocument/references", { a, b, target })
  wait(function()
    return vim.fn.line("$") == 2 and text():find("source.txt") and text():find("target sample.txt")
  end, "references were not grouped by file")
  keys("l")
  wait(function()
    return vim.fn.line("$") == 4 and text():find("int A") and text():find("int B")
  end, "reference group did not expand")
  keys("q")
  keys("<leader>cr")
  reply("textDocument/references", { target })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("int external")
  end, "a single reference must stay in the list")
  assert(vim.fn.bufloaded(other) == 0, "code snippets must not load the target buffer")
  keys("q")
  local selected
  local function choose()
    require("azalea.relations.view").files({ source, other }, function(path)
      assert(api.nvim_get_current_win() == origin, "picker retained focus")
      selected = path
    end)
    wait(function()
      return vim.bo.filetype == "azalea_relations" and vim.fn.line("$") == 2
    end, "counterpart list not rendered")
  end
  choose()
  keys("q")
  assert(not selected)
  choose()
  keys("j<CR>")
  assert(selected == other)
  assert(api.nvim_get_current_buf() == buf and vim.deep_equal(history, vim.fn.getjumplist()))
end

local function exercise_pending()
  local history, count = vim.fn.getjumplist(), #requests
  local columns, lines = vim.o.columns, vim.o.lines
  vim.o.columns, vim.o.lines = 40, 14
  keys("<leader>cp<leader>cp")
  assert(#requests == count + 1, "repeat preview restarted the pending lookup")
  reply("textDocument/definition", target)
  wait(function()
    return vim.bo.filetype == "azalea_definition" and text():find("external")
  end, "second press did not focus the pending preview")
  keys("<leader>cp")
  assert(#requests == count + 1 and vim.bo.filetype == "azalea_definition")
  keys("q")
  assert(api.nvim_get_current_win() == origin and vim.deep_equal(history, vim.fn.getjumplist()))
  keys("<leader>cr")
  local distant = base .. "/distant.txt"
  vim.fn.writefile(vim.fn.map(vim.fn.range(1, 30), '"target " .. v:val'), distant)
  reply("textDocument/references", { row(16, "distant", distant) })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("target 16")
  end, "missing narrow reference list")
  keys("jp")
  wait(function()
    local win = win_with("azalea_snippet")
    return win
      and api.nvim_win_call(win, function()
        return table.concat(vim.fn.getline("w0", "w$"), "\n"):find("target 16")
      end)
  end, "narrow preview did not follow selection")
  keys("p<Esc>")
  assert(not win_with("azalea_snippet") and api.nvim_get_current_win() == origin)
  vim.o.columns, vim.o.lines = columns, lines

  keys("<leader>cm:<Esc>")
  reply("textDocument/implementation", target)
  assert(api.nvim_get_current_buf() == buf, "a late jump redirected the command line")

  keys("<leader>cp<leader>cp<Esc>")
  reply("textDocument/definition", target)
  assert(not win_with("azalea_definition"), "late reply beat scheduled Escape cleanup")
  keys("<leader>cp")
  vim.cmd.split()
  local split = api.nvim_get_current_win()
  api.nvim_set_current_win(origin)
  reply("textDocument/definition", target)
  assert(not win_with("azalea_definition"), "switching between windows resurrected a preview")
  keys("<leader>cp<leader>cp")
  reply("textDocument/definition", target)
  wait(function()
    return vim.bo.filetype == "azalea_definition" and text():find("external")
  end, "preview did not settle")
  api.nvim_set_current_win(split)
  wait(function()
    return not win_with("azalea_definition")
  end, "preview survived focus moving to another split")
  assert(api.nvim_get_current_win() == split)
  api.nvim_set_current_win(origin)
  api.nvim_win_close(split, true)
  keys("<leader>cp<leader>cp")
  reply("textDocument/definition", a)
  keys("<CR>")
  assert(api.nvim_get_current_win() == origin and vim.fn.line(".") == 1 and not win_with("azalea_definition"))
  keys("<C-o>")
  assert(vim.fn.line(".") == 4, "preview jump lost native history")
  keys("<leader>cp")
  local old = #requests
  keys("<leader>cm")
  assert(cancelled[old])
  reply("textDocument/implementation", a)
  requests[old].callback(nil, target)
  assert(api.nvim_get_current_win() == origin and vim.fn.line(".") == 1 and not win_with("azalea_definition"))
  keys("<C-o>")
  assert(vim.fn.line(".") == 4)
end

local function exercise_navigation()
  local function lsp(event, id)
    api.nvim_exec_autocmds(event, {
      group = "AzaleaDefinition",
      buffer = buf,
      data = { client_id = id or client.id },
    })
  end
  local function mapped()
    return vim.fn.maparg("gd", "n", false, true).callback
  end
  local function custom() end
  assert(vim.fn.maparg("gd", "n") == "")
  vim.keymap.set("n", "gd", custom)
  lsp("LspAttach")
  assert(mapped() == custom, "shadowed a global gd mapping")
  vim.keymap.del("n", "gd")
  lsp("LspAttach")
  local owned = assert(mapped())
  lsp("LspDetach", client.id + 1)
  assert(mapped() == owned, "lost gd while another client remained")
  supports_definition = false
  local count = #requests
  api.nvim_win_set_cursor(0, { 5, 11 })
  keys("gd")
  assert(#requests == count and vim.fn.line(".") == 1, "missing native gd fallback")
  supports_definition = true
  keys("gd")
  local link = { targetUri = b.uri, targetSelectionRange = b.range, targetRange = a.range }
  reply("textDocument/definition", { b, link })
  assert(vim.fn.line(".") == 4 and api.nvim_get_current_win() == origin)
  keys("<C-o>")
  assert(vim.fn.line(".") == 1, "definition lost jump history")
  keys("gd")
  reply("textDocument/definition", { a, b })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("int A") and text():find("int B")
  end, "two definitions in one file must offer a choice")
  keys("q")
  keys("<leader>cp")
  reply("textDocument/definition", { a, b })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("int A") and text():find("int B")
  end, "multiple definition previews must offer a choice")
  keys("q")
  keys("<leader>cm")
  reply("textDocument/implementation", { link })
  assert(vim.fn.line(".") == 4 and api.nvim_get_current_win() == origin, "single implementation did not jump")

  local fn = vim.fn
  local function export()
    keys("<M-q>")
    wait(function()
      return vim.bo.buftype == "quickfix"
    end, "Quickfix did not open")
    local items = fn.getqflist()
    vim.cmd.cclose()
    assert(api.nvim_get_current_win() == origin)
    return items
  end
  fn.setqflist({}, " ", { title = "prior", items = { { bufnr = buf, lnum = 1 } } })
  local prior = fn.getqflist({ id = 0 }).id
  keys("<leader>cr")
  reply("textDocument/references", { a, b, target })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("target sample.txt")
  end, "missing groups")
  assert(fn.getqflist({ id = 0 }).id == prior, "browsing changed Quickfix")
  local items = export()
  assert(#items == 2 and items[1].lnum == 1 and items[2].lnum == 4 and items[2].col == 5)
  assert(items[1].bufnr == buf and items[2].text == "int B() {")
  vim.cmd("silent colder")
  assert(fn.getqflist({ id = 0 }).id == prior, "export overwrote Quickfix history")
  keys("<leader>cm")
  reply("textDocument/implementation", { target, row(3, "B", other) })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("int external") and text():find("值😀 B")
  end, "two implementations in one file must offer a choice")
  keys("G")
  items = export()
  assert(#items == 1 and items[1].lnum == 3 and items[1].col == #"值😀 " + 1, vim.inspect(items))
  assert(fn.bufloaded(other) == 0, "export opened an external buffer")
  local previous = fn.getqflist({ id = 0 }).id
  keys("<leader>cr")
  reply("textDocument/references", { a, target })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("source.txt")
  end, "missing references")
  keys("<M-q>q")
  keys("<leader>cr")
  reply("textDocument/references", { row(3, "third", huge) })
  wait(function()
    return vim.bo.filetype == "azalea_relations" and text():find("Line 3")
  end, "unavailable snippet should retain the position")
  assert(fn.getqflist({ id = 0 }).id == previous, "cancelled export replaced Quickfix")
  items = export()
  assert(#items == 1 and items[1].lnum == 3 and items[1].col == 0 and fn.bufloaded(huge) == 0)
  keys("gd")
  local current = api.nvim_win_get_cursor(0)
  api.nvim_exec_autocmds("LspDetach", { buffer = buf, data = { client_id = client.id } })
  assert(cancelled[#requests], "pending definition lookup survived LSP detach")
  reply("textDocument/definition", target)
  assert(api.nvim_get_current_buf() == buf and vim.deep_equal(api.nvim_win_get_cursor(0), current))
  assert(not mapped(), "gd remained after last detach")
  lsp("LspAttach")
  vim.keymap.set("n", "gd", custom, { buf = buf })
  lsp("LspDetach")
  lsp("LspAttach")
  assert(mapped() == custom, "removed or replaced user gd")
  vim.keymap.del("n", "gd", { buf = buf })

  require("azalea.config").options.navigation.gd = "native"
  require("azalea.relations").setup()
  lsp("LspAttach")
  assert(vim.fn.maparg("gd", "n") == "")
  keys("<leader>cd")
  reply("textDocument/definition", a)
  assert(vim.fn.line(".") == 1 and api.nvim_get_current_win() == origin)
end

local get_clients, get_client_by_id = vim.lsp.get_clients, vim.lsp.get_client_by_id
vim.lsp.get_clients = function(filter)
  if filter and filter.bufnr == buf then
    if filter.method == "textDocument/definition" and not supports_definition then
      return {}
    end
    return { client }
  end
  return get_clients(filter)
end
vim.lsp.get_client_by_id = function(id)
  if id == client.id then
    return client
  end
  return get_client_by_id(id)
end
local ok, err = xpcall(function()
  exercise()
  exercise_pending()
  exercise_navigation()
end, debug.traceback)
vim.lsp.get_clients, vim.lsp.get_client_by_id = get_clients, get_client_by_id
assert(ok, err)

local read = require("azalea.ui.snippet").read
local limited, draft, stale
read(huge, 3, function(lines, _, reason)
  limited = not lines and reason:find("limit")
end)
api.nvim_buf_set_lines(buf, 0, 1, false, { "unsaved" })
read(source, 1, function(lines, line)
  draft = lines[line]
end)
read(source, 1, function()
  stale = true
end)()
wait(function()
  return limited and draft == "unsaved"
end, "disk budget or unsaved text not respected")
assert(not stale and vim.fn.bufloaded(huge) == 0)
vim.cmd.bwipeout({ bang = true })
vim.fn.delete(base, "rf")
