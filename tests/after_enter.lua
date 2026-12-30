vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    vim.schedule(function()
      local ok, err = xpcall(function()
        assert(vim.v.vim_did_enter == 1)
        assert(vim.v.errmsg == "", vim.v.errmsg)
        local suite = vim.env.AZALEA_TEST_SUITE
        local tests = vim.env.AZALEA_ROOT .. "/tests/"
        if suite == "standalone" then
          assert(#vim.api.nvim_get_runtime_file("lua/azalea/config.lua", true) == 0)
          assert(not package.loaded.devon)
          local fixture = dofile(tests .. "fixtures/standalone_console.lua")
          fixture.selftest()
          for name in pairs(package.loaded) do
            assert(not name:match("^azalea%."), "Unexpected host module " .. name)
          end
        elseif
          vim.tbl_contains(
            { "git", "language", "optional", "relations", "browser", "workflow", "changes", "projects" },
            suite
          )
        then
          assert(vim.g.azalea_provisioned and vim.env.PATH == vim.env.AZALEA_TEST_PATH)
          dofile(tests .. suite .. "_spec.lua")
          if suite == "browser" then
            dofile(tests .. "snippet_spec.lua")
          end
          assert(vim.env.PATH == vim.env.AZALEA_TEST_PATH and #_G.__azalea_net_attempts == 0)
        elseif suite == "ui" then
          dofile(tests .. "ui_spec.lua")
        else
          dofile(tests .. "core_spec.lua")
        end
        assert(vim.fn.writefile({ "ok" }, vim.env.HOME .. "/passed") == 0)
      end, debug.traceback)
      if not ok then
        io.stderr:write(err .. "\n")
        vim.cmd("cquit 1")
      end
      vim.cmd("qa!")
    end)
  end,
})
