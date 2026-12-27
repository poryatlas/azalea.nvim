local M = {}

function M.setup()
  local options = require("azalea.config").options
  local features = options.features
  if features.mini_ai then
    -- Keep native selection and Tree-sitter's two-key objects untouched.
    require("mini.ai").setup({
      mappings = {
        around = "",
        inside = "",
        around_next = "aN",
        inside_next = "iN",
        around_last = "aL",
        inside_last = "iL",
      },
    })
  end
  if features.mini_pairs then
    require("mini.pairs").setup()
    vim.api.nvim_create_autocmd("FileType", {
      pattern = { "miniinput", "devon_prompt" },
      callback = function(ev)
        vim.b[ev.buf].minipairs_disable = true
      end,
    })
  end
  if features.mini_tabline then
    require("mini.tabline").setup({ show_icons = options.icon_style == "glyph" })
  end
  if features.mini_notify then
    require("mini.notify").setup({
      lsp_progress = { enable = false },
      window = { config = { border = "none" } },
      content = {
        format = function(notification)
          return notification.msg
        end,
      },
    })
  end
end

return M
