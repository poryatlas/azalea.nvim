local options = require("azalea.config").options
local ascii = options.icon_style == "ascii"
local hints = options.keyhelp

return require("azalea.lazy").spec("which-key.nvim", {
  lazy = not hints.auto_popup,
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
    delay = hints.delay,
    triggers = hints.auto_popup and { { "<leader>", mode = "n" } } or {},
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
      { "<leader>w", group = "Windows" },
    },
    icons = ascii
        and { mappings = false, separator = ">", breadcrumb = ">", ellipsis = "...", keys = { NL = "Enter" } }
      or nil,
    -- Use Neovim key names instead of WhichKey's font-dependent formatter.
    replace = ascii and { key = { { "<BS>", "Backspace" }, { "<(%w+)>", "%1" } } } or nil,
  },
})
