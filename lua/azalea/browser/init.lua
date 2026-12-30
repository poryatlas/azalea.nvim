local api = vim.api
local M = {}

function M.before_save()
  local views = package.loaded["azalea.browser.views"]
  return views and views.before_save() or function() end
end

function M.close()
  local views = package.loaded["azalea.browser.views"]
  if views then
    views.close()
  end
end

function M.setup()
  local function toggle(kind, path)
    if vim.g.azalea_provisioned == false then
      return vim.notify("Project browsing requires the installed Azalea plugins.", vim.log.levels.WARN)
    end
    require("azalea.browser.views").toggle(kind, path)
  end
  vim.keymap.set("n", "<leader>e", function()
    toggle("project")
  end, { desc = "Browse project files" })
  vim.keymap.set("n", "<leader>co", function()
    toggle("outline")
  end, { desc = "Browse document outline" })

  -- A directory argument is an explicit request to browse. Leave a bare
  -- start, multiple files, and later :edit operations alone.
  if vim.fn.argc() ~= 1 then
    return
  end
  local path = vim.fs.abspath(vim.fn.argv(0))
  if vim.fn.isdirectory(path) ~= 1 then
    return
  end
  path = vim.uv.fs_realpath(path) or path
  api.nvim_create_autocmd("VimEnter", {
    once = true,
    nested = true,
    callback = function()
      local buf = api.nvim_get_current_buf()
      if
        vim.g.azalea_provisioned == false
        or vim.bo.modified
        or vim.uv.fs_realpath(api.nvim_buf_get_name(buf)) ~= path
      then
        return
      end
      -- :mksession serializes the argument list even after the directory
      -- buffer is deleted. Replaying "$argadd ." would list it again.
      if vim.fn.argc() == 1 and vim.uv.fs_realpath(vim.fn.argv(0)) == path then
        vim.cmd("%argdelete")
      end
      vim.cmd.enew()
      if api.nvim_buf_is_valid(buf) and #vim.fn.win_findbuf(buf) == 0 then
        api.nvim_buf_delete(buf, {})
      end
      toggle("project", path)
    end,
  })
end

return M
