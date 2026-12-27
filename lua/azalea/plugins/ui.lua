local spec = require("azalea.lazy").spec
local options = require("azalea.config").options
local catppuccin = options.colorscheme == nil or vim.startswith(options.colorscheme, "catppuccin")

return {
  spec("catppuccin", { lazy = true, enabled = catppuccin }),
  spec("mini.nvim", {
    lazy = false,
    config = function()
      require("mini.icons").setup({ style = options.icon_style })
      local line = require("mini.statusline")
      local ui = require("azalea.ui")
      ui.statusline_active = function()
        local mode, hl = line.section_mode({ trunc_width = 100 })
        return line.combine_groups({
          { hl = hl, strings = { mode } },
          {
            hl = "MiniStatuslineDevinfo",
            strings = { line.section_diagnostics({ trunc_width = 80 }), line.section_lsp({ trunc_width = 75 }) },
          },
          "%<",
          { hl = "MiniStatuslineFilename", strings = { line.section_filename({ trunc_width = 120 }) } },
          "%=",
          { hl = "MiniStatuslineDevinfo", strings = { ui.status_segment() } },
          { hl = hl, strings = { line.section_location({ trunc_width = 80 }) } },
        })
      end
      line.setup({ content = { active = ui.statusline_active }, use_icons = options.icon_style == "glyph" })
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
  spec("which-key.nvim", {
    keys = { { "<leader>?", "<cmd>WhichKey<cr>", desc = "Show key mappings" } },
    opts = { triggers = {} },
  }),
}
