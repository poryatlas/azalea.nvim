local M = {}

local function owned(buf)
  return #vim.lsp.get_clients({ bufnr = buf }) > 0
end

function M.setup()
  local lint = require("lint")
  local tools = require("azalea.core.toolchains")
  local namespace = lint.get_namespace("shellcheck")
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("AzaleaLint", { clear = true }),
    callback = function(ev)
      vim.diagnostic.reset(namespace, ev.buf)
    end,
  })
  vim.api.nvim_create_user_command("AzaleaLint", function()
    if vim.bo.filetype ~= "sh" or vim.bo.buftype ~= "" or vim.b.azalea_plain_read or owned(0) then
      vim.notify("Use :AzaleaLint in a shell buffer without an attached LSP", vim.log.levels.WARN)
      return
    end
    local project, err = tools.project()
    if err then
      vim.notify(err, vim.log.levels.WARN)
      return
    end
    local tool = tools.resolve("shellcheck", { root = project })
    if tool.status ~= "ok" then
      vim.notify(tool.error, vim.log.levels.WARN)
      return
    end
    lint.try_lint("shellcheck", {
      wrap_linter = function(linter)
        linter.cmd = tool.path
        -- Always check the current text, including edits not yet saved.
        linter.args = { "--format", "json1", "-" }
        local parse = linter.parser
        linter.parser = function(output, buf)
          -- The server may have attached while ShellCheck was running.
          return owned(buf) and {} or parse(output)
        end
        return linter
      end,
    })
  end, { desc = "Run ShellCheck once" })
end

return M
