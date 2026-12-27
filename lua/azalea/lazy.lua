local M = {}
local manifest = require("azalea.plugin_manifest")

local plugins = {}
for _, plugin in ipairs(manifest) do
  plugins[plugin.name] = plugin
end

function M.selected(plugin)
  return plugin.tier == "core"
    or plugin.tier == "tier2" and require("azalea.config").options.features[plugin.feature] == true
end

function M.spec(name, opts)
  local plugin = assert(plugins[name], "Unknown plugin " .. name)
  opts[1], opts.name, opts.branch = plugin.repo, name, plugin.branch
  if not M.selected(plugin) then
    opts.enabled = false
  end
  return opts
end

-- Startup checks the concrete module entry. Health additionally checks syntax and revision.
function M.entry(name)
  if name == "grug-far.nvim" then
    return "lua/grug-far.lua"
  end
  local plugin = plugins[name]
  local module = plugin.module or name:gsub("%.nvim$", "")
  return plugin.entry or "lua/" .. module:gsub("%.", "/") .. "/init.lua"
end

-- Installer only. The clean pass exercises Core even if a local theme disables
-- Catppuccin. The exact pass must reproduce the selection from the locked profile.
function M.verify(pins, pass)
  local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.fn.stdpath("config") .. "/lazy-lock.json"), "\n"))
  local expected = {}
  for _, row in ipairs(vim.fn.readfile(pins)) do
    local name, repo, sha = row:match("^([^\t]+)\t([^\t]+)\t(%x+)$")
    assert(name and plugins[name].repo == repo and lock[name].commit == sha, "Selection differs from shipped lock")
    expected[name] = true
  end
  for _, p in ipairs(manifest) do
    if pass == "exact" then
      assert(M.selected(p) == (expected[p.name] == true), "Profile selection changed for " .. p.name)
    end
    if M.selected(p) and (pass == "clean" or p.tier == "tier2") then
      if p.name == "vim-fugitive" then
        require("lazy").load({ plugins = { p.name } })
        assert(vim.fn.exists(":Git") == 2 and vim.fn.exists("*FugitiveHead") == 1, p.name)
      elseif p.name == "friendly-snippets" then
        local base = vim.fn.stdpath("data") .. "/lazy/" .. p.name .. "/"
        for _, file in ipairs({ "package.json", "snippets/cpp/cpp.json" }) do
          assert(vim.json.decode(table.concat(vim.fn.readfile(base .. file), "\n")), file)
        end
      elseif p.module then
        assert(require(p.module), p.name)
      end
    end
  end
end

function M.setup()
  local base = vim.fn.stdpath("data") .. "/lazy/"
  local missing = {}
  for _, plugin in ipairs(manifest) do
    if M.selected(plugin) then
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
    spec = { { import = "azalea.plugins" } },
    install = { missing = false },
    checker = { enabled = false },
    -- The pinned plugin/gitsigns.lua calls setup() with defaults before
    -- lazy can pass our filters. The Git spec owns that one setup call.
    performance = { rtp = { disabled_plugins = { "gitsigns" } } },
    rocks = { enabled = false },
    pkg = { enabled = false },
    local_spec = false,
    change_detection = { enabled = false },
  })
  return true
end

return M
