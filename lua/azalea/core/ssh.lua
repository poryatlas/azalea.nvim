local M = {}
local osc52 = require("vim.ui.clipboard.osc52")

-- Keep the exact register type and trailing empty lines, which a text-only
-- terminal round trip cannot distinguish. Each selection owns its own cache.
local function selection(reg, bidirectional)
  local send = osc52.copy(reg)
  local cached = {}
  local function copy(lines, regtype)
    cached = { vim.deepcopy(lines), regtype }
    send(lines)
  end
  local function paste()
    return vim.deepcopy(cached)
  end
  return copy, bidirectional and osc52.paste(reg) or paste
end

function M.setup()
  local bidirectional = require("azalea.config").options.features.osc52_bidirectional
  local provider = { name = "Azalea OSC 52", copy = {}, paste = {}, cache_enabled = 0 }
  for _, reg in ipairs({ "+", "*" }) do
    provider.copy[reg], provider.paste[reg] = selection(reg, bidirectional)
  end
  vim.g.clipboard = provider
end

return M
