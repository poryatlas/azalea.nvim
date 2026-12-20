local M = {}

local function path()
  local root = require("azalea.core.root").resolve()
  return vim.fn.stdpath("state") .. "/azalea/sessions/" .. vim.fn.sha256(root) .. ".vim"
end

local function save()
  local file = path()
  local devon = package.loaded.devon
  if devon then
    local ok, result = pcall(devon.close_all)
    if not ok or result == false then
      vim.notify("Session save cancelled. Devon cleanup failed: " .. tostring(result), vim.log.levels.WARN)
      return
    end
  end
  vim.fn.mkdir(vim.fs.dirname(file), "p", 448)
  vim.cmd.mksession({ args = { vim.fn.fnameescape(file) }, bang = true })
end

local function load()
  local file = path()
  if vim.fn.filereadable(file) ~= 1 then
    vim.notify("No saved session for this project", vim.log.levels.INFO)
    return
  end
  vim.cmd.source(vim.fn.fnameescape(file))
end

function M.setup()
  vim.keymap.set("n", "<leader>ss", save, { desc = "Save project session" })
  vim.keymap.set("n", "<leader>sl", load, { desc = "Load project session" })
end

return M
