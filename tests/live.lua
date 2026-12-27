-- Observe the real transport before any plugin can initialize a client.
local api, home, path = vim.api, vim.env.HOME, vim.env.PATH
local start, requests = vim.lsp.rpc.start, {}
vim.lsp.rpc.start = function(cmd, ...)
  local rpc = start(cmd, ...)
  local request = rpc.request
  rpc.request = function(method, params, ...)
    if method == "initialize" then
      requests[#requests + 1] = { cmd = cmd, capabilities = vim.deepcopy(params.capabilities) }
    end
    return request(method, params, ...)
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
  vim.cmd.enew({ bang = true })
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
  local count, drained = #requests, false
  vim.cmd("doautocmd FileType")
  vim.schedule(function()
    drained = true
  end)
  assert(vim.wait(1000, function()
    return drained
  end))
  assert(attached(server, second) == other and #requests == count)
  vim.cmd.file(first .. "/returned.cpp")
  assert(attached("clangd", first) == id, "failed to reuse the original project client")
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
