local M = {}

function M.setup()
  local function switch()
    require("azalea.lang.counterpart").switch()
  end
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("AzaleaCounterpart", { clear = true }),
    callback = function(event)
      if event.match == "c" or event.match == "cpp" then
        vim.keymap.set("n", "<leader>ch", switch, { buffer = event.buf, desc = "Switch C/C++ header and source" })
      elseif vim.fn.maparg("<leader>ch", "n", false, true).callback == switch then
        vim.keymap.del("n", "<leader>ch", { buffer = event.buf })
      end
    end,
  })
  vim.keymap.set("n", "<leader>fk", function()
    require("azalea.ui.shortcuts").open()
  end, { desc = "Find shortcuts" })
  if require("azalea.config").options.features.window_keys then
    for _, key in ipairs({ "h", "j", "k", "l" }) do
      vim.keymap.set("n", "<C-" .. key .. ">", "<C-w>" .. key, { desc = "Window " .. key })
    end
    vim.keymap.set("n", "<leader>-", "<C-w>s", { desc = "Horizontal split" })
    vim.keymap.set("n", "<leader>|", "<C-w>v", { desc = "Vertical split" })
    vim.keymap.set("n", "<leader>we", "<C-w>=", { desc = "Equalize windows" })
  end
  vim.keymap.set("n", "<leader>uu", function()
    if vim.bo.buftype ~= "" or not vim.bo.modifiable or vim.bo.readonly then
      vim.notify("Open a writable document to browse undo history", vim.log.levels.WARN)
      return
    end
    vim.cmd.packadd("nvim.undotree")
    vim.cmd.Undotree()
  end, { desc = "Toggle undo history" })
end

return M
