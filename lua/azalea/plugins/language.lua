local spec = require("azalea.lazy").spec
local options = require("azalea.config").options
local cpp = require("azalea.lang.cpp")

-- Native snippets leave the VS Code case transforms in friendly-snippets'
-- C++ guard unresolved. Keep Blink's edit range, including the leading '#'.
local function guards(context, items)
  if vim.bo[context.bufnr].filetype == "cpp" then
    for _, item in ipairs(items) do
      if item.label == "#guard" and item.insertText:find("${TM_DIRECTORY/", 1, true) then
        local file = vim.api.nvim_buf_get_name(context.bufnr)
        local parts = vim.fs.basename(vim.fs.dirname(file)) .. "_" .. vim.fs.basename(file)
        local guard = "INCLUDE_" .. parts:upper():gsub("[^A-Z0-9_]", "_") .. "_"
        item.insertText = ("#ifndef %s\n#define %s\n\n$0\n\n#endif  // %s"):format(guard, guard, guard)
        item.textEdit.newText = item.insertText
      end
    end
  end
  return items
end

local function completion()
  local features = options.features
  local keymap = { preset = "default" }
  -- Keep Ctrl-Y/Ctrl-E, native indentation and snippet traversal available.
  if options.completion.confirm == "enter" then
    keymap["<CR>"] = { "accept", "fallback" }
  elseif options.completion.confirm == "tab" then
    keymap["<Tab>"] = { "accept", "snippet_forward", "fallback" }
  end
  local sources = {
    providers = {
      snippets = {
        opts = { friendly_snippets = features.friendly_snippets },
        transform_items = features.friendly_snippets and guards or nil,
      },
    },
  }
  if features.lazydev then
    sources.per_filetype = { lua = { "lazydev", inherit_defaults = true } }
    sources.providers.lazydev = { name = "LazyDev", module = "lazydev.integrations.blink", score_offset = 100 }
  end
  return {
    enabled = function()
      return vim.bo.buftype == "" and not vim.b.azalea_plain_read and not vim.b.azalea_largefile
    end,
    cmdline = { enabled = false },
    keymap = keymap,
    fuzzy = { implementation = "lua", prebuilt_binaries = { download = false } },
    sources = sources,
    completion = {
      list = { selection = { auto_insert = false } },
      documentation = {
        auto_show = true,
        auto_show_delay_ms = 300,
        update_delay_ms = 300,
        window = { border = require("azalea.ui.theme").border, max_width = 72, max_height = 14 },
      },
      menu = {
        border = require("azalea.ui.theme").border,
        draw = {
          columns = options.icon_style == "ascii" and { { "label", "label_description", gap = 1 }, { "kind" } } or nil,
        },
      },
    },
  }
end

return {
  spec("blink.cmp", { lazy = false, main = "blink.cmp", opts = completion }),
  spec("nvim-lspconfig", {
    lazy = false,
    dependencies = { "blink.cmp" },
    config = cpp.setup,
  }),
  spec("conform.nvim", {
    lazy = true,
    opts = {
      formatters_by_ft = { c = { "clang-format" }, cpp = { "clang-format" } },
      formatters = { ["clang-format"] = cpp.formatter },
    },
    init = function()
      vim.keymap.set("n", "<leader>cf", function()
        cpp.format(0)
      end, { desc = "Format C/C++ with clang-format" })
      if options.autoformat then
        vim.api.nvim_create_autocmd("BufWritePre", {
          group = vim.api.nvim_create_augroup("AzaleaFormat", { clear = true }),
          callback = function(ev)
            if not vim.b[ev.buf].azalea_largefile then
              cpp.format(ev.buf)
            end
          end,
        })
      end
    end,
  }),
}
