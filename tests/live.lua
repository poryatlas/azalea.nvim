-- Observe the real transport before any plugin can initialize a client.
local api, home, path = vim.api, vim.env.HOME, vim.env.PATH
local start, requests = vim.lsp.rpc.start, {}
local outgoing_unavailable = false
vim.lsp.rpc.start = function(cmd, ...)
  local rpc = start(cmd, ...)
  local request = rpc.request
  rpc.request = function(method, params, handler, ...)
    if method == "initialize" then
      requests[#requests + 1] = { cmd = cmd, capabilities = vim.deepcopy(params.capabilities) }
    elseif method == "callHierarchy/outgoingCalls" then
      -- clangd 18 advertises call hierarchy but only implements incoming calls.
      local reply = handler
      handler = function(err, ...)
        outgoing_unavailable = err and err.code == vim.lsp.protocol.ErrorCodes.MethodNotFound
        return reply(err, ...)
      end
    end
    return request(method, params, handler, ...)
  end
  return rpc
end

local function check(name, ext, server, args)
  local root = home .. "/" .. name
  local file = root .. "/main." .. ext
  local before = #requests
  local begin = vim.uv.hrtime()
  vim.cmd.edit(file)
  assert(
    vim.wait(15000, function()
      return #vim.lsp.get_clients({ bufnr = 0 }) == 1
    end),
    server .. " did not attach"
  )
  if vim.env.AZALEA_PARSER_CACHE then
    assert(vim.treesitter.highlighter.active[api.nvim_get_current_buf()] and vim.wo.foldmethod == "expr")
  end
  local client = vim.lsp.get_clients({ bufnr = 0 })[1]
  assert(client.name == server and client.root_dir == root)
  local req = requests[before + 1]
  assert(req and #requests == before + 1)
  assert(vim.deep_equal(req.cmd, vim.list_extend({ vim.fn.exepath(server) }, args)), vim.inspect(req.cmd))
  local item = req.capabilities.textDocument.completion.completionItem
  assert(item.snippetSupport and item.insertReplaceSupport and vim.tbl_contains(item.resolveSupport.properties, "data"))

  -- clangd can return lexical words while still parsing the first document.
  -- Request symbols first so that completion exercises the actual build flags.
  local result = client:request_sync("textDocument/documentSymbol", {
    textDocument = vim.lsp.util.make_text_document_params(),
  }, 15000, 0)
  assert(result and not result.err and #result.result > 0, vim.inspect(result))
  print(("%s %s open to first symbols %.1f ms"):format(server, ext, (vim.uv.hrtime() - begin) / 1e6))

  if server == "clangd" then
    local call, queried = client.request, {}
    client.request = function(self, method, ...)
      queried[method] = true
      return call(self, method, ...)
    end
    local usage = assert(vim.fn.getline(2):find("Example", 1, true))
    api.nvim_win_set_cursor(0, { 2, usage - 1 })
    assert(vim.fn.maparg("gd", "n", false, true).buffer == 1)
    api.nvim_feedkeys("gd", "xt", false)
    assert(vim.wait(3000, function()
      return vim.fn.line(".") == 1 and vim.fn.expand("<cword>") == "Example"
    end) and queried["textDocument/definition"], "gd did not jump to the definition")
    api.nvim_feedkeys(vim.keycode("<C-o>"), "xt", false)
    assert(vim.fn.line(".") == 2 and vim.fn.col(".") == usage, "failed to return to the use site")
    print("LSP definition and return passed for " .. ext)
    local header = root .. "/main.h"
    assert(vim.fn.writefile({ "int main(void);" }, header) == 0)
    api.nvim_feedkeys(vim.keycode("<leader>ch"), "xt", false)
    assert(vim.wait(3000, function()
      return api.nvim_buf_get_name(0) == header
    end) and queried["textDocument/switchSourceHeader"])
    client.request = call
    vim.cmd.edit(file)
    print("Source/header switch passed for " .. ext)
  end

  -- The field exists under this name only when the server uses CMake's database.
  api.nvim_win_set_cursor(0, { 2, assert(vim.fn.getline(2):find("AZ_FIELD")) - 1 })
  local found
  vim.keymap.set("i", "<F12>", function()
    local cmp = require("blink.cmp")
    cmp.show({ providers = { "lsp" } })
    found = vim.wait(15000, function()
      for _, entry in ipairs(cmp.get_items()) do
        if entry.client_id == client.id and entry.label:find("database_member", 1, true) then
          return true
        end
      end
    end, 10)
  end, { buffer = true })
  api.nvim_feedkeys(vim.keycode("i<F12><Esc>"), "xt", false)
  assert(found, server .. " did not complete the project field")
  print(("%s %s open to first Blink completion %.1f ms"):format(server, ext, (vim.uv.hrtime() - begin) / 1e6))
  local original = vim.fn.readfile(file)
  vim.cmd.write()
  assert(vim.deep_equal(original, vim.fn.readfile(file)), "default write formatted the file")
  api.nvim_feedkeys(vim.keycode("<leader>cf"), "xt", false)
  assert(vim.tbl_contains(api.nvim_buf_get_lines(0, 0, -1, false), "     return value.AZ_FIELD;"))
  api.nvim_buf_set_lines(0, -1, -1, false, { "int err = undefined_identifier;" })
  assert(
    vim.wait(15000, function()
      for _, d in ipairs(vim.diagnostic.get(0, { severity = vim.diagnostic.severity.ERROR })) do
        if d.message:find("undefined_identifier", 1, true) then
          return true
        end
      end
    end, 20),
    server .. " failed to diagnose a missing identifier"
  )
  vim.cmd("AzaleaPlainRead!")
  assert(vim.b.azalea_plain_read and #vim.lsp.get_clients({ bufnr = 0 }) == 0)
  assert(vim.fn.maparg("gd", "n") == "", "gd mapping survived LSP detach")
  vim.cmd.enew({ bang = true })
end

local function navigation()
  local root = home .. "/Cpp [1]/"
  vim.cmd.edit(root .. "first.cpp")
  local origin, source = api.nvim_get_current_win(), api.nvim_get_current_buf()
  api.nvim_win_set_cursor(0, { 2, assert(vim.fn.getline(2):find("leaf")) - 1 })

  -- The second translation unit is never opened. Wait for clangd to index it
  -- before exercising the mappings, without assuming a particular result order.
  local indexed, deadline = false, vim.uv.hrtime() + 15e9
  repeat
    local client = vim.lsp.get_clients({ bufnr = 0, name = "clangd" })[1]
    if client then
      local params = vim.lsp.util.make_position_params(origin, client.offset_encoding)
      params.context = { includeDeclaration = false }
      local refs = client:request_sync("textDocument/references", params, 2000, 0)
      for _, ref in ipairs(refs and refs.result or {}) do
        if vim.uri_to_fname(ref.uri) == root .. "second.cpp" then
          indexed = true
        end
      end
    end
    if not indexed then
      vim.wait(100)
    end
  until indexed or vim.uv.hrtime() >= deadline
  assert(indexed, "clangd did not index the second caller")

  local function keys(seq)
    api.nvim_feedkeys(vim.keycode(seq), "mx", false)
  end
  local function preview()
    for _, win in ipairs(api.nvim_list_wins()) do
      local buf = api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "azalea_definition" then
        return api.nvim_buf_get_lines(buf, 0, 1, false)[1]
      end
    end
  end
  keys("<leader>cp")
  assert(
    vim.wait(5000, function()
      return (preview() or ""):find("inline int leaf", 1, true)
    end),
    "missing definition preview from shared.hpp"
  )
  assert(api.nvim_get_current_win() == origin and api.nvim_get_current_buf() == source)
  assert(vim.fn.bufloaded(root .. "shared.hpp") == 0, "preview loaded the header")
  keys("<Esc>")
  assert(
    vim.wait(1000, function()
      return not preview()
    end),
    "definition preview stayed open"
  )

  local function tree(key, first, second)
    keys("<leader>c" .. key)
    assert(
      vim.wait(5000, function()
        if vim.bo.filetype == "azalea_relations" then
          local rows = table.concat(api.nvim_buf_get_lines(0, 0, -1, false), "\n")
          return rows:find(first, 1, true) and (rows:find(second, 1, true) or key == "u" and outgoing_unavailable)
        end
      end),
      "incomplete relationship view for <leader>c" .. key
    )
    if key == "r" then
      assert(vim.fn.line("$") == 2, "expected one collapsed reference group per file")
    end
    keys("q")
    assert(api.nvim_get_current_win() == origin and api.nvim_get_current_buf() == source)
  end
  tree("r", "first.cpp", "second.cpp")
  tree("i", "call_first", "call_second")
  tree("l", "call_first", "call_second")
  api.nvim_win_set_cursor(0, { 2, assert(vim.fn.getline(2):find("call_first")) - 1 })
  tree("u", "call_first", "leaf")
  print("Cross-file preview, grouped references, incoming calls and resume passed")
  print(outgoing_unavailable and "UNAVAILABLE clangd outgoing calls" or "Outgoing calls passed")
end

local function drain()
  local drained = false
  vim.schedule(function()
    drained = true
  end)
  assert(vim.wait(1000, function()
    return drained
  end))
end

-- :file keeps the buffer and its filetype. The new path alone must select
-- the right workspace, even when the destination directory does not exist.
local function rename_project()
  local first = home .. "/Cpp [1]"
  local alternate = vim.fn.executable("ccls") == 1
  local second = home .. (alternate and "/alternate" or "/C project")
  local function attached(server, root)
    assert(
      vim.wait(15000, function()
        local clients = vim.lsp.get_clients({ bufnr = 0, _uninitialized = true })
        local client = clients[1]
        return #clients == 1 and client.initialized and client.name == server and client.root_dir == root
      end),
      "expected only " .. server .. " at " .. root
    )
    return vim.lsp.get_clients({ bufnr = 0 })[1].id
  end

  vim.cmd.edit(first .. "/new.cpp")
  local id = attached("clangd", first)
  local buf = api.nvim_get_current_buf()
  vim.cmd.file(second .. "/nested/missing/renamed.cpp")
  local server = alternate and "ccls" or "clangd"
  local other = attached(server, second)
  assert(other ~= id and api.nvim_get_current_buf() == buf)
  local count = #requests
  vim.cmd("doautocmd FileType")
  drain()
  assert(attached(server, second) == other and #requests == count)
  vim.cmd.file(first .. "/returned.cpp")
  assert(attached("clangd", first) == id, "failed to reuse the original project client")

  -- Keep a running client in the first project. A stale scheduled start can
  -- reuse it and send the destination document even if it immediately detaches.
  local rpc = assert(vim.lsp.get_client_by_id(id)).rpc
  local notify, sent = rpc.notify, {}
  rpc.notify = function(method, params, ...)
    if method == "textDocument/didOpen" or method == "textDocument/didClose" then
      sent[params.textDocument.uri] = method
    end
    return notify(method, params, ...)
  end
  local moved = second .. "/moved.cpp"
  vim.cmd.edit(first .. "/queued.cpp")
  vim.cmd.file(moved)
  assert(attached(server, second) == other)
  assert(not sent[vim.uri_from_fname(moved)], "old server saw the renamed document")

  local projects = require("azalea.config").options.projects
  local saved = projects[second]
  projects[second] = { invalid_cpp_lsp = true }
  local broken = second .. "/broken.cpp"
  vim.cmd.edit(first .. "/queued-again.cpp")
  vim.cmd.file(broken)
  drain()
  assert(#vim.lsp.get_clients({ bufnr = 0, _uninitialized = true }) == 0)
  assert(not sent[vim.uri_from_fname(broken)], "old server saw a document with a broken binding")
  projects[second] = saved
  rpc.notify = notify

  -- E95 emits BufFilePre without the corresponding BufFilePost.
  local original = first .. "/original.cpp"
  vim.cmd.edit(original)
  assert(attached("clangd", first) == id)
  local taken = second .. "/taken.cpp"
  local conflict = api.nvim_create_buf(true, false)
  api.nvim_buf_set_name(conflict, taken)
  local ok, err = pcall(vim.cmd.file, taken)
  assert(not ok and tostring(err):find("E95"), tostring(err))
  drain()
  assert(api.nvim_buf_get_name(0) == original and vim.lsp.buf_is_attached(0, id), "E95 lost the original client")
  print("Cross-project :file rebinding passed")
end

local function run()
  assert(vim.v.errmsg == "", vim.v.errmsg)
  if require("azalea.config").options.autoformat then
    local file = home .. "/C project/main.c"
    vim.cmd.edit(file)
    vim.cmd.write()
    assert(vim.tbl_contains(vim.fn.readfile(file), "     return value.AZ_FIELD;"))
    print("Opt-in format on save passed")
  else
    check("C project", "c", "clangd", {})
    check("Cpp [1]", "cpp", "clangd", { "--compile-commands-dir=" .. home .. "/outside build" })
    navigation()
    if vim.fn.executable("ccls") == 1 then
      check("alternate", "cpp", "ccls", { "-v=-2" })
    end
    rename_project()
  end
  assert(vim.env.PATH == path)
  assert(vim.fn.writefile({ "ok" }, home .. "/passed") == 0)
end

api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    local ok, err = xpcall(run, debug.traceback)
    if not ok then
      io.stderr:write(err .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end),
})
