-- -c runs after init.lua registers its own VimEnter hooks.
local mode = assert(vim.env.AZALEA_SMOKE_MODE)
local marker = assert(vim.env.AZALEA_SMOKE_MARKER)

local function check_health()
  local tests = vim.fs.dirname(vim.env.AZALEA_SMOKE_POST) .. "/"
  local health_report = dofile(tests .. "health_report.lua")
  local verify_ui = dofile(tests .. "base_ui_health.lua")
  verify_ui(health_report())
end

local function verify()
  assert(_G.__azalea_smoke_pre_ran == true, "no pre-init network observer")
  assert(vim.g.azalea_provisioned == true, "unprovisioned startup")
  assert(vim.v.vim_did_enter == 1, "VimEnter did not complete")
  assert(vim.v.errmsg == "", vim.v.errmsg)
  if mode == "project" or mode == "oil" then
    assert(
      vim.bo.filetype == "azalea_project" and not package.loaded.oil,
      "expected project tree, got " .. vim.bo.filetype
    )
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
