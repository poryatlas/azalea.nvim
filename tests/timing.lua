-- Measure first use through the actual binding, including fd and fzf startup.
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    local ok, err = xpcall(function()
      assert(vim.g.azalea_provisioned and vim.v.errmsg == "", vim.v.errmsg)
      local begin = vim.uv.hrtime()
      vim.fn.maparg("<leader>ff", "n", false, true).callback()
      assert(
        vim.wait(5000, function()
          local buf = vim.api.nvim_get_current_buf()
          if vim.bo[buf].buftype == "terminal" then
            return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false)):find("azalea_sample", 1, true) ~= nil
          end
        end, 1),
        "no file picker result"
      )
      local elapsed = (vim.uv.hrtime() - begin) / 1e6
      local job = vim.b.terminal_job_id
      vim.api.nvim_chan_send(job, "\027")
      assert(
        vim.wait(3000, function()
          return vim.bo.buftype ~= "terminal"
        end, 5),
        "picker did not exit"
      )
      assert(vim.fn.writefile({ ("%.1f"):format(elapsed) }, vim.env.HOME .. "/picker") == 0)
    end, debug.traceback)
    if not ok then
      io.stderr:write(err .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end),
})
