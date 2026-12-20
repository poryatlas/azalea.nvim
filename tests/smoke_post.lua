-- -c runs after init.lua registers its own VimEnter hooks.
local mode = assert(vim.env.AZALEA_SMOKE_MODE)
local marker = assert(vim.env.AZALEA_SMOKE_MARKER)

local function check_health()
  local started = vim.uv.hrtime()
  vim.cmd("silent checkhealth azalea")
  local elapsed = (vim.uv.hrtime() - started) / 1e6
  assert(elapsed <= 5000, "checkhealth exceeded 5000ms: " .. elapsed)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local verify_ui = dofile(vim.fs.dirname(vim.env.AZALEA_SMOKE_POST) .. "/base_ui_health.lua")
  verify_ui(lines)
end

local function verify()
  assert(_G.__azalea_smoke_pre_ran == true, "no pre-init network observer")
  assert(vim.g.azalea_provisioned == true, "unprovisioned startup")
  assert(vim.v.vim_did_enter == 1, "VimEnter did not complete")
  assert(vim.v.errmsg == "", vim.v.errmsg)
  if mode == "oil" then
    assert(vim.bo.filetype == "oil", "expected oil, got " .. vim.bo.filetype)
  elseif mode == "health" then
    check_health()
  else
    assert(mode == "startup", mode)
  end
  local hits = assert(_G.__azalea_net_attempts)
  assert(#hits == 0, "IP operations attempted: " .. table.concat(hits, ", "))
  assert(vim.fn.writefile({ "ok" }, marker) == 0)
end

vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    -- Drain work scheduled from plugin VimEnter callbacks, including delayed jobs.
    vim.wait(100, function()
      return false
    end, 10)
    vim.schedule(function()
      local ok, err = xpcall(verify, debug.traceback)
      if not ok then
        io.stderr:write(err .. "\n")
        vim.cmd("cquit 1")
      end
      vim.cmd("qa!")
    end)
  end),
})
