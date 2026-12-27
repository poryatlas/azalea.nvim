local M = {}
local api = vim.api
local terminal

local function running()
  if not terminal or not api.nvim_buf_is_valid(terminal) then
    return false
  end
  local id = vim.b[terminal].terminal_job_id
  return id and vim.fn.jobwait({ id }, 0)[1] == -1
end

local function toggle()
  if running() then
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      if api.nvim_win_get_buf(win) == terminal then
        vim.cmd.stopinsert()
        if #api.nvim_tabpage_list_wins(0) == 1 then
          api.nvim_win_set_buf(win, api.nvim_create_buf(true, false))
        else
          api.nvim_win_hide(win)
        end
        return
      end
    end
    vim.cmd("botright 12split")
    api.nvim_win_set_buf(0, terminal)
  else
    if terminal and api.nvim_buf_is_valid(terminal) then
      api.nvim_buf_delete(terminal, { force = true })
    end
    vim.cmd("botright 12new")
    vim.cmd.terminal()
    terminal = api.nvim_get_current_buf()
    vim.b[terminal].azalea_terminal = true
    vim.bo[terminal].bufhidden = "hide"
    vim.bo[terminal].buflisted = false
  end
  vim.cmd.startinsert()
end

function M.setup()
  vim.keymap.set("n", "<leader>tt", toggle, { desc = "Toggle shared terminal" })
end

return M
