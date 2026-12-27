local M = {}
local api = vim.api
local hover = "textDocument/hover"

-- Observe Esc without consuming it or replacing a user mapping. Both
-- providers create a dedicated scratch buffer that is wiped on close.
function M.watch(origin, marker)
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local source = api.nvim_win_get_buf(origin)
  local ns = vim.on_key(function(key, typed)
    if key ~= "\27" and typed ~= "\27" then
      return
    end
    local current = api.nvim_get_current_win()
    local owner = current == origin and api.nvim_get_current_buf() == source
    if (owner or current == win) and api.nvim_get_mode().mode == "n" then
      vim.schedule(function()
        -- Gitsigns marks its window after BufWinEnter. Also leave a preview
        -- converted into a regular split alone.
        if
          api.nvim_win_is_valid(win)
          and vim.w[win][marker]
          and api.nvim_win_get_buf(win) == buf
          and api.nvim_win_get_config(win).relative ~= ""
        then
          api.nvim_win_close(win, true)
        end
      end)
    end
  end)
  -- CursorMoved can wipe a Git preview without firing WinClosed.
  api.nvim_buf_attach(buf, false, {
    on_detach = function()
      vim.on_key(nil, ns)
    end,
  })
end

function M.setup()
  -- Native LSP sets the hover focus ID after BufWinEnter and before
  -- bufhidden=wipe, for both plaintext and Markdown responses.
  api.nvim_create_autocmd("OptionSet", {
    group = api.nvim_create_augroup("AzaleaHover", { clear = true }),
    pattern = "bufhidden",
    callback = function()
      if vim.v.option_new == "wipe" and vim.v.option_old ~= "wipe" and vim.w[hover] then
        local origin = api.nvim_win_get_config(0).win
        if origin and api.nvim_win_get_buf(origin) == vim.w[hover] then
          M.watch(origin, hover)
        end
      end
    end,
  })
end

return M
