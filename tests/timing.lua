local api, fn = vim.api, vim.fn
local function measure(label, keys, ready)
  local start = vim.uv.hrtime()
  api.nvim_feedkeys(vim.keycode(keys), "mx", false)
  assert(vim.wait(3000, ready, 1), label .. " did not finish")
  assert(vim.v.errmsg == "", vim.v.errmsg)
  return ("%s %.1f ms"):format(label, (vim.uv.hrtime() - start) / 1e6)
end

local function browsing()
  local metrics = {}
  local sample = "azalea_sample.cpp"
  assert(vim.uv.fs_stat(sample).size == 0, "expected the empty timing fixture")
  local lines = {}
  for i = 1, 100 do
    lines[#lines + 1] = ("struct Sample%d {"):format(i)
    lines[#lines + 1] = "  int a, b, c, d, e;"
    lines[#lines + 1] = "  void read(); void write(); void start(); void stop();"
    lines[#lines + 1] = "};"
  end
  assert(fn.writefile(lines, sample) == 0)
  metrics[1] = measure("First project tree", "<Space>e", function()
    return vim.bo.filetype == "azalea_project" and fn.getline(2):find(sample, 1, true)
  end)
  api.nvim_win_set_cursor(0, { 2, 0 })
  metrics[2] = measure("First file preview (including debounce)", "p", function()
    for _, win in ipairs(api.nvim_list_wins()) do
      local first = api.nvim_buf_get_lines(api.nvim_win_get_buf(win), 0, 1, false)[1]
      if first and first:find(lines[1], 1, true) then
        return true
      end
    end
  end)
  assert(fn.bufloaded(sample) == 0)
  api.nvim_feedkeys("q", "mx", false)
  if vim.env.AZALEA_PARSER_CACHE and vim.env.AZALEA_PARSER_CACHE ~= "" then
    vim.lsp.enable("clangd", false)
    vim.lsp.enable("ccls", false)
    vim.cmd.edit(sample)
    metrics[3] = measure("C++ outline (500 compact rows)", "<Space>co", function()
      return vim.bo.filetype == "azalea_outline" and api.nvim_buf_line_count(0) == 500
    end)
    metrics[4] = measure("Show all (1000 rows)", "a", function()
      return api.nvim_buf_line_count(0) == 1000
    end)
    api.nvim_feedkeys("q", "mx", false)
    metrics[5] = measure("Reopen unchanged outline (1000 rows)", "<Space>co", function()
      return vim.bo.filetype == "azalea_outline" and api.nvim_buf_line_count(0) == 1000
    end)
    api.nvim_feedkeys("q", "mx", false)

    local file = "generated.c"
    local out = assert(io.open(file, "w"))
    out:write("static const int values[] = {\n", ("        1,\n"):rep(99998), "};\n")
    out:close()
    local start = vim.uv.hrtime()
    vim.cmd.edit(file)
    vim.cmd.redraw()
    metrics[6] = ("C first redraw (100000 lines) %.1f ms"):format((vim.uv.hrtime() - start) / 1e6)
    assert(vim.b.azalea_largefile and vim.bo.modifiable and vim.wo.foldmethod == "indent")
    start = vim.uv.hrtime()
    vim.cmd("normal! G")
    vim.cmd.redraw()
    metrics[7] = ("Jump to last line %.1f ms"):format((vim.uv.hrtime() - start) / 1e6)
    assert(fn.line(".") == 100000 and vim.v.errmsg == "", vim.v.errmsg)
  end
  assert(fn.writefile(metrics, vim.env.HOME .. "/browsing") == 0)
end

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
      browsing()
    end, debug.traceback)
    if not ok then
      io.stderr:write(err .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end),
})
