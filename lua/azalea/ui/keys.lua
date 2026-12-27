local ascii = require("azalea.config").options.icon_style == "ascii"

return require("azalea.lazy").spec("which-key.nvim", {
  cmd = "WhichKey",
  keys = {
    {
      "<leader>?",
      function()
        vim.cmd.WhichKey("<leader>")
      end,
      desc = "Show project shortcuts",
    },
  },
  opts = {
    triggers = {},
    plugins = { marks = false, registers = false, spelling = { enabled = false } },
    -- Label existing prefixes only. WhichKey drops empty groups per buffer.
    spec = {
      { "<leader>", group = "Project" },
      { "<leader>?", hidden = true },
      { "<leader>b", group = "Buffers" },
      { "<leader>c", group = "Code" },
      { "<leader>f", group = "Find" },
      { "<leader>h", group = "Git hunks" },
      { "<leader>s", group = "Sessions & replace" },
      { "<leader>t", group = "Terminal" },
      { "<leader>u", group = "Undo" },
    },
    icons = ascii
        and { mappings = false, separator = ">", breadcrumb = ">", ellipsis = "...", keys = { NL = "Enter" } }
      or nil,
    -- Use Neovim key names instead of WhichKey's font-dependent formatter.
    replace = ascii and { key = { { "<BS>", "Backspace" }, { "<(%w+)>", "%1" } } } or nil,
  },
})
