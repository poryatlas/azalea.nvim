-- Child process using the complete installation with only one switch on.
local function check()
  local enabled = assert(vim.env.AZALEA_FEATURE)
  local plugins = require("lazy.core.config").plugins
  local count = 0
  for _, p in ipairs(require("azalea.plugin_manifest")) do
    local expected = p.tier == "core" or p.feature == enabled
    assert((plugins[p.name] ~= nil) == expected, p.name)
    if expected then
      count = count + 1
      if p.tier == "tier2" and p.module then
        assert(require(p.module), p.module)
      end
    end
  end
  assert((vim.fn.maparg("-", "n") ~= "") == (enabled == "oil"))
  assert((vim.fn.maparg("<C-h>", "n") ~= "") == (enabled == "window_keys"))
  assert(vim.tbl_count(plugins) == count, "unexpected dependency")
  assert((#vim.api.nvim_get_runtime_file("snippets/cpp/cpp.json", true) > 0) == (enabled == "friendly_snippets"))
  assert((vim.fn.exists("#AzaleaProgress#LspProgress") == 1) == (enabled ~= "fidget"))
  for key, global in pairs({
    mini_ai = "MiniAi",
    mini_notify = "MiniNotify",
    mini_pairs = "MiniPairs",
    mini_tabline = "MiniTabline",
  }) do
    assert((_G[global] ~= nil) == (enabled == key), global)
  end
  assert(vim.env.PATH == vim.env.AZALEA_TEST_PATH)
  assert((vim.env.VSCODE_DIFF_NO_AUTO_INSTALL == "1") == (enabled == "codediff"))
  assert((vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL == "1") == (enabled == "codediff"))
  assert(vim.v.errmsg == "", vim.v.errmsg)
end

vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    local ok, error_message = xpcall(check, debug.traceback)
    if not ok then
      io.stderr:write(error_message .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end),
})
