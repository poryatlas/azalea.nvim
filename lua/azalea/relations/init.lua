local api, M = vim.api, {}

-- Servers can register or withdraw definition support after LspAttach. Check
-- on demand without wrapping global LSP handlers. This expression is non-
-- recursive, so gd (including a count) falls through to the native motion.
local function definition()
  if not vim.lsp.get_clients({ bufnr = api.nvim_get_current_buf(), method = "textDocument/definition" })[1] then
    return "gd"
  end
  return "<Cmd>lua require('azalea.relations.explorer').open('definition', 'Go to definition')<CR>"
end

local function on_lsp(ev)
  if ev.event == "LspAttach" then
    local unmapped = api.nvim_buf_call(ev.buf, function()
      return vim.fn.maparg("gd", "n") == ""
    end)
    if unmapped then
      vim.keymap.set("n", "gd", definition, { buf = ev.buf, expr = true, desc = "Go to definition" })
    end
    return
  end
  -- LspDetach fires while the departing client is still attached.
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = ev.buf })) do
    if client.id ~= ev.data.client_id then
      return
    end
  end
  for _, mapping in ipairs(api.nvim_buf_get_keymap(ev.buf, "n")) do
    if mapping.lhs == "gd" and mapping.callback == definition then
      vim.keymap.del("n", "gd", { buf = ev.buf })
      break
    end
  end
end

function M.setup()
  local function bind(key, name, title)
    vim.keymap.set("n", "<leader>c" .. key, function()
      require("azalea.relations.explorer").open(name, title)
    end, { desc = title })
  end
  bind("i", "incomingCalls", "Incoming calls")
  bind("u", "outgoingCalls", "Outgoing calls")
  bind("l", "resume", "Resume call tree")
  bind("p", "preview", "Preview definition")
  bind("r", "references", "References by file")
  bind("m", "implementation", "Implementations by file")
  local group = api.nvim_create_augroup("AzaleaDefinition", { clear = true })
  if require("azalea.config").options.navigation.gd == "native" then
    if vim.fn.maparg("<leader>cd", "n") == "" then
      bind("d", "definition", "Go to definition")
    end
  else
    api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, { group = group, callback = on_lsp })
  end
end

return M
