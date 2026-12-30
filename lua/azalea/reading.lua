local api, fn, ts = vim.api, vim.fn, vim.treesitter
local M = {}

local function brief(diagnostic)
  local text = diagnostic.message:match("^[^\r\n]*")
  return fn.strchars(text) > 80 and fn.strcharpart(text, 0, 77) .. "..." or text
end

local scopes = {
  namespace_definition = true,
  class_specifier = true,
  struct_specifier = true,
  class_definition = true,
  class_declaration = true,
  function_definition = true,
  function_declaration = true,
  function_item = true,
  method_declaration = true,
  method_definition = true,
}

local function scope_name(node)
  -- C/C++ names can sit below several pointer/reference declarators.
  local name = node:field("name")[1] or node:field("declarator")[1]
  while name do
    local inner = name:field("declarator")[1]
    if not inner then
      local first, _, start = name:start()
      local last, _, stop = name:end_()
      if first == last and stop - start <= 160 then
        return ts.get_node_text(name, 0)
      end
      return
    end
    name = inner
  end
end

-- Read only the active highlighter's existing tree. Never parse a buffer or
-- request document symbols during a statusline redraw.
local last
function M.context(budget)
  local buf = api.nvim_get_current_buf()
  if
    budget < 4
    or vim.bo.buftype ~= ""
    or vim.b.azalea_largefile
    or vim.b.azalea_plain_read
    or not ts.highlighter.active[buf]
  then
    return ""
  end
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local tick = api.nvim_buf_get_changedtick(buf)
  if not last or last.buf ~= buf or last.tick ~= tick or last.row ~= row or last.col ~= col then
    local node = ts.get_node({ ignore_injections = true })
    if not node then
      return ""
    end
    local names = {}
    while node do
      if scopes[node:type()] then
        names[#names + 1] = scope_name(node)
      end
      node = node:parent()
    end
    last = { buf = buf, row = row, col = col, tick = tick, names = names }
  end
  local result = ""
  for _, name in ipairs(last.names) do
    local candidate = name .. (result == "" and "" or "::" .. result)
    if fn.strdisplaywidth(candidate) > budget then
      break
    end
    result = candidate
  end
  return result
end

function M.setup()
  vim.diagnostic.config({
    virtual_text = function(_, buf)
      if vim.b[buf].azalea_largefile or vim.b[buf].azalea_plain_read then
        return false
      end
      return { current_line = true, format = brief, prefix = ">" }
    end,
  })
  vim.keymap.set("n", "<leader>cz", function()
    require("azalea.folds").toggle()
  end, { desc = "Fold function bodies or restore previous folds" })
end

return M
