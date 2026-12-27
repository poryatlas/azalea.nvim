local spec = require("azalea.lazy").spec
local options = require("azalea.config").options
local ascii = options.icon_style == "ascii"

local function reading(buf)
  return vim.b[buf].azalea_largefile
    or vim.b[buf].azalea_plain_read
    or vim.api.nvim_buf_line_count(buf) >= options.largefile.max_lines
end

return {
  spec("ts-comments.nvim", { lazy = false, opts = {} }),
  spec("quicker.nvim", {
    ft = "qf",
    opts = {
      highlight = { load_buffers = false },
      edit = { enabled = false },
      type_icons = ascii and { E = "E ", W = "W ", I = "I ", N = "N ", H = "H " } or nil,
    },
  }),
  spec("nvim-treesitter-context", {
    lazy = false,
    main = "treesitter-context",
    opts = {
      max_lines = 3,
      on_attach = function(buf)
        return not reading(buf)
      end,
    },
  }),
  spec("render-markdown.nvim", {
    ft = "markdown",
    opts = function()
      local opts = ascii and require("azalea.optional.markdown")() or {}
      opts.ignore = reading
      opts.latex = { enabled = false }
      return opts
    end,
  }),
  spec("aerial.nvim", {
    cmd = { "AerialToggle", "AerialOpen" },
    opts = {
      -- Aerial compares with '>' while Azalea's thresholds are inclusive.
      disable_max_lines = math.max(1, options.largefile.max_lines - 1),
      disable_max_size = math.max(1, options.largefile.max_bytes - 1),
      filter_kind = {
        cpp = { "Class", "Constructor", "Enum", "Function", "Interface", "Module", "Method", "Struct", "Namespace" },
      },
    },
  }),
  spec("fidget.nvim", {
    lazy = false,
    opts = {
      notification = { override_vim_notify = false },
      progress = {
        display = { progress_icon = "...", done_icon = "ok" },
        notification_group = function(msg)
          return msg.lsp_client.name .. "#" .. msg.lsp_client.id
        end,
        clear_on_detach = function(id)
          local client = vim.lsp.get_client_by_id(id)
          return client and client.name .. "#" .. id
        end,
      },
    },
  }),
  spec("lazydev.nvim", { ft = "lua", opts = { integrations = { cmp = false } } }),
  spec("clangd_extensions.nvim", {
    cmd = { "ClangdAST", "ClangdSwitchSourceHeader", "ClangdTypeHierarchy", "ClangdSymbolInfo", "ClangdMemoryUsage" },
  }),
  spec("friendly-snippets", { lazy = false }),
  spec("nvim-lint", {
    cmd = "AzaleaLint",
    config = function()
      require("azalea.optional.lint").setup()
    end,
  }),
  spec("codediff.nvim", {
    cmd = "CodeDiff",
    init = function()
      vim.env.VSCODE_DIFF_NO_AUTO_INSTALL = "1"
      vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL = "1"
    end,
    config = function()
      require("azalea.optional.native").codediff()
    end,
  }),
  spec("mason.nvim", {
    cmd = "Mason",
    config = function()
      require("azalea.optional.native").mason()
    end,
  }),
}
