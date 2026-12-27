local api, fn, ts = vim.api, vim.fn, vim.treesitter
local scenario = assert(vim.env.AZALEA_PARSER_CASE)
local ready = scenario == "ready" or scenario == "mini"

local function test_language(lang)
  local file = "sample." .. lang
  local kind = lang == "cpp" and "class" or "struct"
  local lines = {
    kind .. " Thing {",
    "  int ok;",
    "};",
    "int sum(int left, int right) {",
    "  return left + right;",
    "}",
  }
  assert(fn.writefile(lines, file) == 0)
  vim.cmd.edit(file)
  local buf = api.nvim_get_current_buf()
  assert(vim.bo.filetype == lang and vim.bo.modifiable)
  if not ready then
    assert(not ts.highlighter.active[buf])
    assert(#api.nvim_get_runtime_file("parser/cpp.so", true) == 0)
    return
  end
  assert(ts.highlighter.active[buf] and vim.b.azalea_largefile)
  local abi = ts.language.inspect(lang).abi_version
  assert(abi >= ts.minimum_language_version and abi <= ts.language_version)
  for _, group in ipairs({ "highlights", "folds", "indents", "injections", "locals", "textobjects" }) do
    local path = api.nvim_get_runtime_file("queries/" .. lang .. "/" .. group .. ".scm", false)[1]
    assert(path:find("/azalea-parsers/set.", 1, true), path)
    assert(ts.query.get(lang, group), group)
  end
  local captures = ts.get_captures_at_pos(buf, 4, 3)
  assert(vim.iter(captures):any(function(item)
    return item.capture == "keyword.return" and item.lang == lang
  end))
  vim.cmd("normal! zx")
  assert(vim.wo.foldmethod == "expr" and fn.foldlevel(2) > 0 and fn.foldlevel(5) > 0)
  for _, key in ipairs({ "an", "in" }) do
    assert(fn.maparg(key, "x", false, true).desc:find("node"))
  end
  local selections = {
    af = { 5, 5, table.concat(lines, "\n", 4, 6) },
    ["if"] = { 5, 5, "return left + right;" },
    ac = { 2, 6, kind .. " Thing {\n  int ok;\n}" },
    ic = { 2, 6, "{\n  int ok;\n}" },
    aa = { 4, 10, "int left," },
    ia = { 4, 10, "int left" },
  }
  for key, expected in pairs(selections) do
    for _, mode in ipairs({ "v" .. key .. "y", "y" .. key }) do
      api.nvim_win_set_cursor(0, { expected[1], expected[2] })
      vim.cmd.normal(mode)
      assert(fn.getreg('"') == expected[3], mode .. ": " .. vim.inspect(fn.getreg('"')))
    end
  end
  vim.cmd.AzaleaPlainRead()
  assert(not ts.highlighter.active[buf] and vim.bo.readonly and not vim.wo.foldenable)
  vim.cmd.edit()
  assert(ts.highlighter.active[buf] and vim.bo.modifiable and vim.wo.foldenable)
  vim.cmd.enew()
  assert(vim.wo.foldmethod == "manual")
end

api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(function()
    local ok, err = xpcall(function()
      assert(vim.g.azalea_provisioned and vim.v.vim_did_enter == 1)
      assert(fn.executable("tree-sitter") == 0 and fn.executable("cc") == 0)
      if ready then
        assert((MiniAi ~= nil) == (scenario == "mini"))
        -- Native Markdown can inject C before the first C buffer loads.
        local parser = api.nvim_get_runtime_file("parser/c.so", false)[1]
        assert(parser:find("/azalea-parsers/set.", 1, true), parser)
        local markdown = api.nvim_get_runtime_file("queries/markdown/highlights.scm", false)[1]
        assert(markdown:find(vim.env.VIMRUNTIME, 1, true), markdown)
        local tree = ts.get_string_parser("```c\nint foo;\n```\n", "markdown")
        tree:parse(true)
        assert(tree:children().c)
      end
      require("azalea.config").options.largefile.max_lines = 6
      test_language("cpp")
      if ready then
        test_language("c")
      end
      assert(fn.maparg("af", "x") == "" and fn.maparg("ia", "o") == "")
      assert(vim.v.errmsg == "", vim.v.errmsg)
      assert(fn.writefile({ "ok" }, vim.env.HOME .. "/" .. scenario) == 0)
    end, debug.traceback)
    if not ok then
      io.stderr:write(err .. "\n")
      vim.cmd("cquit 1")
    end
    vim.cmd("qa!")
  end),
})
