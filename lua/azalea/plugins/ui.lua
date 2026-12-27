local spec = require("azalea.lazy").spec
local options = require("azalea.config").options
local catppuccin = options.colorscheme == nil or vim.startswith(options.colorscheme, "catppuccin")

return {
  spec("catppuccin", { lazy = true, enabled = catppuccin }),
  spec("mini.nvim", {
    lazy = false,
    config = function()
      require("mini.icons").setup({ style = options.icon_style })
      require("azalea.ui.statusline").setup()
      require("azalea.ui.welcome").setup()
      local buffers = require("mini.bufremove")
      buffers.setup()
      -- The non-forced path asks before discarding changes and keeps each split.
      vim.keymap.set("n", "<leader>bd", function()
        buffers.delete(0, false)
      end, { desc = "Delete buffer" })

      local surround = require("mini.surround")
      surround.setup({
        mappings = {
          add = "gsa",
          delete = "gsd",
          replace = "gsr",
          find = "gsf",
          find_left = "gsF",
          highlight = "gsh",
        },
      })
      vim.keymap.set("n", "gsn", surround.update_n_lines, { desc = "Set surround search range" })
      require("azalea.optional.mini").setup()
    end,
  }),
  spec("devon.nvim", { lazy = false }),
  require("azalea.ui.keys"),
}
