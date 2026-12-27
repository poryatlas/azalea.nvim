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
  -- :mksession scripts close windows and change options before :badd can
  -- reject a modified buffer. Check hidden and unnamed drafts as well.
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local opts = vim.bo[buf]
    if opts.modified and (opts.buftype == "" or opts.buftype == "acwrite") then
      local name = vim.fn.strtrans(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t"))
      local message = ("Session not loaded. Save #%d %s first."):format(buf, name ~= "" and name or "[No Name]")
      -- Avoid a hit-enter prompt on long filenames or narrow terminals.
      if vim.fn.strdisplaywidth(message) > vim.v.echospace then
        message = ("Save buffer #%d first."):format(buf)
      end
      vim.notify(message, vim.log.levels.WARN)
      return
    end
  end
  vim.cmd.source(vim.fn.fnameescape(file))
end

function M.setup()
  vim.keymap.set("n", "<leader>ss", save, { desc = "Save project session" })
  vim.keymap.set("n", "<leader>sl", load, { desc = "Load project session" })
end

return M
