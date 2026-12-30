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
  local function toggle()
    api.nvim_feedkeys(vim.keycode("<leader>cz"), "xt", false)
  end
  local sibling = api.nvim_get_current_win()
  vim.cmd.vsplit()
  vim.cmd("1foldclose")
  toggle()
  assert(fn.foldclosed(2) == 1 and fn.foldclosed(5) == 4)
  assert(fn.foldtextresult(4):find("int sum(int left, int right) {  ... +2", 1, true))
  assert(api.nvim_win_call(sibling, function()
    return fn.foldclosed(5)
  end) == -1)
  vim.cmd("normal! zi")
  toggle()
  assert(not vim.wo.foldenable)
  vim.cmd("normal! zi")
  assert(fn.foldclosed(2) == 1 and fn.foldclosed(5) == -1)
  vim.cmd.close()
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

local function test_generated()
  local file = "generated.cpp"
  local lines = {
    "struct Config {",
    "  int a;",
    "  int b;",
    "};",
    "int sum() {",
    "  int n = 0;",
    "  return n;",
    "}",
    "struct Reader {",
    "  int read() {",
    "    int n = 0;",
    "    ++n;",
    "  retry:",
    "    if (n < 0) goto retry;",
    "    return n;",
    "  }",
    "};",
  }
  local function write(n)
    local out = assert(io.open(file, "w"))
    out:write(table.concat(lines, "\n"), "\n", ("//\n"):rep(n - #lines))
    out:close()
  end
  -- The line threshold must work even below 1 MiB and before BufReadPost.
  write(100000)
  local original = ts.foldexpr
  local calls = 0
  ts.foldexpr = function(...)
    calls = calls + 1
    return original(...)
  end
  vim.cmd.edit(file)
  vim.bo.shiftwidth = 2
  vim.cmd("normal! G")
  vim.cmd.redraw()
  ts.foldexpr = original
  local buf = api.nvim_get_current_buf()
  assert(calls == 0 and fn.line(".") == 100000)
  assert(vim.b.azalea_largefile and vim.bo.modifiable and not ts.highlighter.active[buf])
  assert(vim.bo.syntax == "cpp" and fn.synID(1, 1, 1) ~= 0)
  assert(vim.wo.foldmethod == "indent" and fn.foldclosed(2) == -1)
  vim.cmd("normal! 2Gzc")
  vim.cmd("10foldclose")
  assert(fn.foldclosed(12) == 10)
  local original_win = api.nvim_get_current_win()
  vim.cmd.vsplit()
  local folds = require("azalea.folds")
  local status = require("azalea.ui").status
  folds.toggle()
  assert(status():find("Finding functions", 1, true))
  folds.toggle()
  assert(status() == "" and fn.foldclosed(6) == -1)
  folds.toggle()
  local active = api.nvim_get_current_win()
  api.nvim_set_current_win(original_win)
  api.nvim_set_current_win(active)
  assert(status() == "" and fn.foldclosed(6) == -1)
  folds.toggle()
  assert(vim.wait(3000, function()
    return fn.foldclosed(6) == 6
  end))
  assert(status() == "" and fn.foldclosed(2) == 2)
  assert(fn.foldclosed(12) == 10, "a label splitting the function fold opened the enclosing class")
  assert(api.nvim_win_call(original_win, function()
    return fn.foldclosed(6)
  end) == -1)
  folds.toggle()
  assert(fn.foldclosed(2) == 2 and fn.foldclosed(6) == -1)
  vim.cmd.close()
  vim.cmd.AzaleaPlainRead()
  assert(vim.bo.readonly and not vim.wo.foldenable and vim.bo.syntax == "OFF")
  vim.cmd.edit()
  assert(vim.wo.foldmethod == "indent" and vim.wo.foldenable and vim.bo.syntax == "cpp")
  write(#lines)
  vim.cmd.edit()
  assert(ts.highlighter.active[buf] and vim.wo.foldmethod == "expr")
  write(100000)
  vim.cmd.edit()
  assert(not ts.highlighter.active[buf] and vim.wo.foldmethod == "indent" and vim.wo.foldtext == "foldtext()")
  vim.cmd.bwipeout()

  -- A generated table can cross the byte threshold with very few rows.
  local block = "//" .. ("x"):rep(1021) .. "\n"
  local out = assert(io.open(file, "w"))
  out:write(block:rep(8192))
  out:close()
  vim.cmd.edit(file)
  assert(api.nvim_buf_line_count(0) == 8192 and vim.b.azalea_largefile)
  assert(not ts.highlighter.active[api.nvim_get_current_buf()] and vim.wo.foldmethod == "indent")
  vim.cmd.bwipeout()
end

local function test_context()
  require("azalea.config").options.largefile.max_lines = 25000
  local file = "scope.cpp"
  fn.writefile({
    "namespace net {",
    "class Socket {",
    "  int value;",
    "  int read() {",
    "    return value;",
    "  }",
    "};",
    "}",
  }, file)
  vim.cmd.edit(file)
  vim.cmd("normal! zx")
  api.nvim_win_set_cursor(0, { 5, 5 })
  local reading = require("azalea.reading")
  assert(reading.context(40) == "net::Socket::read")
  assert(reading.context(12) == "Socket::read" and reading.context(4) == "read")
  local width = vim.o.columns
  vim.o.columns = 124
  assert(MiniStatusline.active():find("net::Socket::read", 1, true))
  vim.o.columns = 54
  assert(not MiniStatusline.active():find("Socket", 1, true))
  vim.o.columns = width
  vim.cmd("2foldclose")
  local folds = require("azalea.folds")
  folds.toggle()
  assert(fn.foldclosed(3) == -1 and fn.foldclosed(5) == 4)
  api.nvim_buf_set_lines(0, 0, 0, false, { "// inserted above the fold" })
  assert(vim.wait(1000, function()
    return fn.foldclosed(6) == 5
  end))
  folds.toggle()
  assert(fn.foldclosed(6) == 3)
  vim.cmd("3foldopen")
  assert(fn.foldclosed(6) == -1)
  api.nvim_buf_set_lines(0, 4, 5, false, { "  int read(", "    int source) {" })
  ts.get_parser(0):parse()
  vim.cmd("normal! zx")
  folds.toggle()
  assert(fn.foldtextresult(5):find("read( int source)", 1, true), fn.foldtextresult(5))
  vim.cmd.bwipeout({ bang = true })
  vim.cmd.enew()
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
        test_context()
        test_generated()
        dofile(vim.env.AZALEA_ROOT .. "/tests/browser_cpp.lua")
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
