local M = {}

function M.setup()
  -- :checkhealth switches buffers before calling the checker. Capture the
  -- origin at creation, forwarding it only when rerunning from a report.
  vim.api.nvim_create_autocmd("BufNew", {
    group = vim.api.nvim_create_augroup("AzaleaHealthSource", { clear = true }),
    callback = function(ev)
      local buf = vim.api.nvim_get_current_buf()
      if buf == ev.buf then
        return
      end
      if vim.bo[buf].filetype == "checkhealth" then
        vim.b[ev.buf].azalea_health_source = vim.b[buf].azalea_health_source
      else
        vim.b[ev.buf].azalea_health_source = { buf = buf, win = vim.api.nvim_get_current_win(), cwd = vim.fn.getcwd() }
      end
    end,
  })

  for _, name in ipairs({
    "ssh",
    "options",
    "root",
    "toolchains",
    "largefile",
    "keymaps",
    "autocmds",
    "changes",
    "sessions",
    "terminal",
  }) do
    local module = require("azalea.core." .. name)
    if module.setup then
      module.setup()
    end
  end
end

return M
