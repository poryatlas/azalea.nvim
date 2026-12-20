local M = {}
local manifest = require("azalea.plugin_manifest")

function M.spec(name, opts)
  for _, plugin in ipairs(manifest) do
    if plugin.name == name then
      opts[1], opts.name, opts.branch = plugin.repo, name, plugin.branch
      return opts
    end
  end
  error("Unknown plugin " .. name)
end

-- Startup checks the concrete module entry. Health additionally checks syntax and revision.
function M.entry(name)
  if name == "grug-far.nvim" then
    return "lua/grug-far.lua"
  end
  return "lua/" .. name:gsub("%.nvim$", "") .. "/init.lua"
end

function M.setup()
  local base = vim.fn.stdpath("data") .. "/lazy/"
  local missing = {}
  for _, plugin in ipairs(manifest) do
    if plugin.tier == "core" and plugin.release == "v0.1" then
      local path = base .. plugin.name .. "/" .. M.entry(plugin.name)
      if vim.fn.filereadable(path) ~= 1 then
        table.insert(missing, path)
      end
    end
  end
  vim.g.azalea_provisioned = #missing == 0
  if #missing > 0 then
    vim.notify(
      "Missing Azalea plugins. Run sh install.sh --install from the checkout.\n" .. table.concat(missing, "\n"),
      vim.log.levels.ERROR
    )
    return false
  end
  vim.opt.rtp:prepend(base .. "lazy.nvim")
  require("lazy").setup({
    spec = { { import = "azalea.plugins.ui" }, { import = "azalea.plugins.navigation" } },
    install = { missing = false },
    checker = { enabled = false },
    rocks = { enabled = false },
    pkg = { enabled = false },
    local_spec = false,
    change_detection = { enabled = false },
  })
  return true
end

return M
