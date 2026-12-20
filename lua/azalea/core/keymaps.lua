local M = {}

function M.setup()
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
