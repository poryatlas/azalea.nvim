-- Each case starts a new editor using the installed copy and the same XDG state.
local api = vim.api
local case = assert(vim.env.AZALEA_UPGRADE_CASE)

local function verify()
  assert(vim.g.azalea_provisioned and require("azalea.config").options.features.mini_ai, "missing installed profile")
  if case == "save" or case == "load" then
    if case == "save" then
      vim.cmd("vsplit second.txt")
      api.nvim_feedkeys(vim.keycode("<Space>ss"), "mx", false)
    else
      api.nvim_feedkeys(vim.keycode("<Space>sl"), "mx", false)
    end
    local files = {}
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      files[#files + 1] = vim.fs.basename(api.nvim_buf_get_name(api.nvim_win_get_buf(win)))
    end
    table.sort(files)
    assert(vim.deep_equal(files, { "first.txt", "second.txt" }), vim.inspect(files))
    assert(vim.fn.winlayout()[1] == "row", "expected side-by-side windows")
  else
    if case == "oil-key" then
      api.nvim_feedkeys("-", "mx", false)
    end
    local expected = case == "oil-key" and "oil" or case
    assert(
      vim.wait(2000, function()
        return vim.bo.filetype == expected
      end),
      "expected " .. expected .. ", got " .. vim.bo.filetype
    )
  end
  assert(vim.v.errmsg == "", vim.v.errmsg)
  assert(vim.fn.writefile({ case }, vim.env.HOME .. "/passed") == 0)
end

api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    local ok, err = xpcall(verify, debug.traceback)
    if not ok then
      io.stderr:write(case .. ": " .. err .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end),
})
