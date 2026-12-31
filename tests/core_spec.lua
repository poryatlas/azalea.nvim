local fn = vim.fn
local uv = vim.uv
local function eq(expected, actual)
  assert(vim.deep_equal(expected, actual), vim.inspect({ expected = expected, actual = actual }))
end

local function write(path, text)
  fn.mkdir(vim.fs.dirname(path), "p")
  assert(fn.writefile({ text }, path) == 0)
end

local function statusline_preferences()
  local config = require("azalea.config")
  eq("ascii", config.options.icon_style)
  eq("powerline", config.options.statusline.style)

  local root = assert(uv.fs_mkdtemp(vim.env.HOME .. "/statusline.XXXXXX"))
  local path = root .. "/lua/azalea/local.lua"
  local function load(profile)
    write(path, "return " .. profile)
    local opts = config.load({ config_root = root })
    eq("loaded", config.state)
    return opts
  end
  local ok, err = xpcall(function()
    for _, icons in ipairs({ "ascii", "glyph" }) do
      for _, style in ipairs({ "powerline", "slant", "bubbles", "blocks" }) do
        local opts = load(("{ icon_style = %q, statusline = { style = %q } }"):format(icons, style))
        eq(icons, opts.icon_style)
        eq(style, opts.statusline.style)
        eq({}, config.diagnostics)
      end
    end
    eq("powerline", load("{ statusline = {} }").statusline.style)
    eq({}, config.diagnostics)

    local function invalid(value, message)
      local opts = load("{ autoformat = true, statusline = " .. value .. " }")
      eq(true, opts.autoformat)
      eq("powerline", opts.statusline.style)
      eq({ { level = "warn", message = message } }, config.diagnostics)
    end
    invalid('"slant"', "statusline expected a table")
    invalid('{ shape = "round" }', "statusline.shape expected a supported preference and value")
    for _, value in ipairs({ '"unknown"', "false", "42", "{}", '"Powerline"' }) do
      invalid("{ style = " .. value .. " }", "statusline.style expected powerline or slant or bubbles or blocks")
    end

    eq("bubbles", load('{ statusline = { style = "bubbles" } }').statusline.style)
    eq("powerline", config.load().statusline.style)
    eq({}, config.diagnostics)
  end, debug.traceback)
  eq(0, fn.delete(root, "rf"))
  config.load()
  assert(ok, err)
end

local function unit()
  local manifest = require("azalea.plugin_manifest")
  local pins = vim.json.decode(table.concat(fn.readfile(vim.env.AZALEA_ROOT .. "/lazy-lock.json"), "\n"))
  eq(28, #manifest)
  eq(28, vim.tbl_count(pins))
  local counts, repos, flags = { core = 0, tier2 = 0 }, {}, {}
  for _, p in ipairs(manifest) do
    assert(p.name:match("^[%w._-]+$") and p.name ~= "." and p.name ~= "..")
    assert(p.repo:match("^[%w._-]+/[%w._-]+$"))
    local lock = assert(pins[p.name])
    counts[p.tier] = counts[p.tier] + 1
    assert(not repos[p.repo] and not p.name:match("^plenary") and not p.name:match("^nui%."))
    repos[p.repo] = true
    if p.tier == "tier2" then
      eq(false, require("azalea.config").options.features[p.feature])
      assert(not flags[p.feature])
      flags[p.feature] = true
    end
    eq(lock.branch, p.branch)
    assert(lock.commit:match("^[0-9a-f]+$") and #lock.commit == 40)
    pins[p.name] = nil
  end
  eq({ core = 16, tier2 = 12 }, counts)
  local config = require("azalea.config")
  local path = fn.stdpath("config") .. "/lua/azalea/local.lua"
  local unrelated = vim.env.HOME .. "/other"
  write(unrelated .. "/lua/azalea/local.lua", 'error("wrong runtimepath")')
  vim.opt.rtp:prepend(unrelated)
  eq(false, config.load().autoformat)
  eq({}, config.diagnostics)
  write(
    path,
    [[return {browser={layout="side",follow="bad",sources={cpp="unknown"},kinds={cpp={"NotASymbol"}}},navigation={gd="bad"},completion={confirm="always"},keyhelp={delay=-2},sessions={auto_save=1}}]]
  )
  local invalid = config.load()
  eq(8, #config.diagnostics)
  eq({ layout = "shared", follow = "gentle", sources = {}, kinds = {} }, invalid.browser)
  eq("lsp", invalid.navigation.gd)
  eq("ctrl-y", invalid.completion.confirm)
  eq(false, invalid.sessions.auto_save)
  local original = vim.notify
  local warnings = {}
  vim.notify = function(msg, level)
    if level == vim.log.levels.WARN then
      table.insert(warnings, msg)
    end
  end
  for _, invalid in ipairs({ "return {", "return require('absent.nested')", "return 4" }) do
    write(path, invalid)
    eq("ascii", config.load().icon_style)
    eq("error", config.diagnostics[1].level)
    assert(#config.diagnostics[1].message > 0)
  end
  assert(vim.wait(500, function()
    return #warnings == 3
  end))
  vim.notify = original
  local a, b = vim.env.HOME .. "/a", vim.env.HOME .. "/b"
  fn.mkdir(a)
  fn.mkdir(b)
  assert(uv.fs_symlink(a, vim.env.HOME .. "/linked"))
  -- A trusted project key is a single directory, even next to a glob match.
  local literal = vim.env.HOME .. "/repo[1]"
  fn.mkdir(literal)
  fn.mkdir(vim.env.HOME .. "/repo1")
  fn.mkdir(literal .. "/$HOME")
  write(
    path,
    'return {projects={["~/repo[1]"]={toolchains={git="/bin/true"}},["~/repo[1]/$HOME"]={toolchains={git="/bin/false"}}}}'
  )
  local projects = config.load().projects
  eq(2, vim.tbl_count(projects))
  eq("/bin/true", projects[literal] and projects[literal].toolchains.git)
  assert(projects[literal .. "/$HOME"], "expanded a literal directory as an environment variable")
  write(
    path,
    [[return { features="all", largefile={max_bytes=0,max_lines=123}, autoformat=true, tools={octo=true,invalid=true}, toolchains={git="/bin/sh",missing="/broken"}, projects={["~/linked"]={toolchains={git="/bin/true"},cpp_lsp={server="xyz"}},["~/b"]={toolchains={git="/broken"}}}}]]
  )
  local opts = config.load()
  eq(nil, opts.projects[a].cpp_lsp)
  eq(false, opts.features.mini_ai)
  eq(true, opts.tools.octo)
  eq(true, opts.autoformat)
  eq({ max_bytes = 1048576, max_lines = 123 }, opts.largefile)
  eq(4, #config.diagnostics)
  local root = require("azalea.core.root")
  write(a .. "/.git", "gitdir: ../actual")
  local file = a .. "/nested/test.lua"
  write(file, "return 0")
  vim.cmd.edit(file)
  vim.cmd.lcd(b)
  eq(a, root.resolve())
  fn.delete(a .. "/.git")
  local get = vim.lsp.get_clients
  vim.lsp.get_clients = function()
    return {
      {
        workspace_folders = {
          { uri = vim.uri_from_fname(a .. "/nested") },
          { uri = vim.uri_from_fname(a) },
          { uri = vim.uri_from_fname(a .. "/nested/t") },
        },
      },
    }
  end
  eq(a .. "/nested", root.resolve())
  vim.lsp.get_clients = get
  eq(b, root.resolve())
  local tools = require("azalea.core.toolchains")
  local before = vim.env.PATH
  eq("toolchains", tools.resolve("git").source)
  eq("/bin/sh", tools.resolve("git", {}).path)
  eq("/bin/true", tools.resolve("git", { root = a }).path)
  eq("broken", tools.resolve("git", { root = b }).status)
  eq("broken", tools.resolve("missing").status)
  eq("host_path", tools.resolve("sh").source)
  eq("missing", tools.resolve("azalea-tool-missing").status)
  eq("unprovisioned", tools.resolve("git").managed_tier)
  fn.mkdir(b .. "/child")
  assert(uv.fs_symlink(b .. "/child", a .. "/link"))
  assert(uv.fs_symlink("/bin/true", b .. "/rg"))
  assert(uv.fs_symlink("/bin/false", a .. "/rg"))
  for _, binding in ipairs({ { opts.toolchains, {} }, { opts.projects[a].toolchains, { root = a } } }) do
    for _, invalid in ipairs({ a .. "/missing/../rg", b .. "/rg\0/missing" }) do
      binding[1].rg = invalid
      eq("broken", tools.resolve("rg", binding[2]).status)
    end
    binding[1].rg = a .. "/link/../rg"
    local tool = tools.resolve("rg", binding[2])
    eq("ok", tool.status)
    eq(binding[1].rg, tool.path)
    eq(0, vim.system({ tool.path }):wait().code)
    binding[1].rg = nil
  end
  eq(before, vim.env.PATH)
  for _, test in ipairs({ { "0.36.0 (build)", true }, { "0.35.99", false }, { "1.0.0", true }, { "?", false } }) do
    eq(test[2], tools.fzf_supported(test[1]))
  end

  local lazy = require("azalea.lazy")
  local notify = vim.notify
  local errors = {}
  vim.notify = function(msg)
    errors[#errors + 1] = msg
  end
  local function missing(name)
    errors = {}
    eq(false, lazy.setup())
    eq(false, vim.g.azalea_provisioned)
    eq(1, #errors)
    assert(errors[1]:find("sh install.sh --install", 1, true) and errors[1]:find(name, 1, true))
  end
  missing("lazy.nvim")
  local base = fn.stdpath("data") .. "/lazy/"
  for _, p in ipairs(manifest) do
    if p.name ~= "flash.nvim" then
      write(base .. p.name .. "/" .. lazy.entry(p.name), "return {}")
    end
  end
  missing("flash.nvim")
  fn.mkdir(base .. "flash.nvim/lua", "p")
  missing("flash.nvim")
  vim.notify = notify
end

local api = vim.api
local function invoke(key)
  local mapping = fn.maparg("<leader>" .. key, "n", false, true)
  assert(mapping.callback, "missing <leader>" .. key)()
end

local function clipboard()
  local provider = assert(vim.g.clipboard)
  local send = api.nvim_ui_send
  local sent = {}
  api.nvim_ui_send = function(s)
    table.insert(sent, s)
  end
  provider.copy["*"]({ "first" }, "v")
  for _, kind in ipairs({ "v", "V", "\22" .. "2" }) do
    local lines = { "test", "" }
    provider.copy["+"](lines, kind)
    lines[1] = "modified"
    local pasted = provider.paste["+"]()
    eq({ { "test", "" }, kind }, pasted)
    pasted[1][1] = "modified again"
    eq({ { "test", "" }, kind }, provider.paste["+"]())
  end
  eq({ { "first" }, "v" }, provider.paste["*"]())
  eq(4, #sent)
  for _, s in ipairs(sent) do
    assert(s:find("]52;", 1, true) and not s:find("?", 1, true))
  end
  api.nvim_ui_send = send
  local osc = require("vim.ui.clipboard.osc52")
  local query, calls = osc.paste, 0
  osc.paste = function()
    return function()
      calls = calls + 1
      return { { "reply" }, "v" }
    end
  end
  local config = require("azalea.config").options
  config.features.osc52_bidirectional = true
  require("azalea.core.ssh").setup()
  vim.g.clipboard.paste["+"]()
  eq(1, calls)
  config.features.osc52_bidirectional = false
  osc.paste = query
  require("azalea.core.ssh").setup()
end

local function refusal(action, token)
  local original, messages = vim.notify, {}
  vim.notify = function(message, level)
    assert(level >= vim.log.levels.WARN)
    table.insert(messages, message)
  end
  local ok, error_message = pcall(action)
  vim.notify = original
  assert(ok, error_message)
  assert(#messages == 1 and messages[1]:find(token, 1, true), vim.inspect(messages))
end

local function reading()
  local home = vim.env.HOME
  local limits = require("azalea.config").options.largefile
  local function open(lines, bytes, expected)
    local path = home .. "/" .. lines .. "-" .. bytes .. ".lua"
    local rows = vim.fn["repeat"]({ "--" }, lines)
    rows[1] = "--" .. string.rep("a", bytes - 3 * lines)
    eq(0, fn.writefile(rows, path))
    eq(bytes, uv.fs_stat(path).size)
    vim.cmd.edit(path)
    eq(expected, not not vim.b.azalea_largefile)
    assert(vim.bo.modifiable and not vim.bo.readonly and vim.wo.foldenable)
    eq("lua", vim.bo.filetype)
    assert(vim.bo.syntax ~= "" or vim.treesitter.highlighter.active[api.nvim_get_current_buf()])
    if expected then
      eq(false, vim.wo.cursorline)
    end
    local key = vim.hl.hl_op and "hl_op" or "on_yank"
    local hits, highlight = 0, vim.hl[key]
    vim.hl[key] = function()
      hits = hits + 1
    end
    vim.cmd("normal! yy")
    vim.hl[key] = highlight
    eq(expected and 0 or 1, hits)
    return path
  end
  vim.o.cursorline = true
  local small = open(1, 1048575, false)
  open(1, 1048576, true)
  open(24999, 74997, false)
  local large = open(25000, 75000, true)
  limits.max_bytes, limits.max_lines = 20, 5
  open(4, 19, false)
  open(5, 15, true)
  open(1, 20, true)
  local bracket = home .. "/pairs.lua"
  write(bracket, "local x = (123456789)")
  local function check_pair(expected)
    api.nvim_win_set_cursor(0, { 1, 10 })
    api.nvim_exec_autocmds("CursorMoved", {})
    eq(
      expected,
      vim.tbl_contains(
        vim.tbl_map(function(m)
          return m.group
        end, fn.getmatches()),
        "MatchParen"
      )
    )
    vim.cmd("normal! %")
    eq(21, fn.col("."))
  end
  vim.cmd.edit(bracket)
  assert(vim.b.azalea_largefile)
  check_pair(false)
  limits.max_bytes, limits.max_lines = 1048576, 25000
  vim.cmd.edit()
  assert(not vim.b.azalea_largefile)
  check_pair(true)
  vim.cmd.AzaleaPlainRead()
  assert(vim.b.azalea_plain_read)
  check_pair(false)
  vim.cmd.edit()
  check_pair(true)
  vim.cmd.edit(large)
  api.nvim_buf_set_lines(0, 0, 1, false, { "-- unsaved" })
  refusal(function()
    vim.cmd.AzaleaPlainRead()
  end, "AzaleaPlainRead!")
  assert(vim.bo.modified and vim.bo.modifiable)
  eq("-- unsaved", fn.getline(1))
  vim.cmd("AzaleaPlainRead!")
  assert(vim.b.azalea_plain_read and vim.bo.readonly and not vim.bo.modifiable and not vim.wo.foldenable)
  assert(vim.bo.syntax == "" or vim.bo.syntax == "OFF")
  assert(not vim.treesitter.highlighter.active[api.nvim_get_current_buf()])
  local first = api.nvim_get_current_win()
  vim.cmd.split()
  vim.cmd.edit(small)
  assert(vim.wo.foldenable and vim.bo.modifiable)
  eq(false, vim.wo[first].foldenable)
  vim.cmd.close()
  vim.cmd.edit()
  assert(not vim.b.azalea_plain_read and vim.bo.modifiable and not vim.bo.readonly and vim.wo.foldenable)
  eq("lua", vim.bo.filetype)
  assert(vim.bo.syntax ~= "" or vim.treesitter.highlighter.active[api.nvim_get_current_buf()])
  vim.cmd.AzaleaPlainRead(small)
  assert(vim.bo.readonly and not vim.bo.modifiable)
  vim.cmd.split()
  vim.cmd.edit()
  for _, win in ipairs(fn.win_findbuf(api.nvim_get_current_buf())) do
    assert(vim.wo[win].foldenable, "plain window options leaked")
  end
  vim.cmd.close()
  vim.cmd.AzaleaPlainRead()
  vim.cmd.edit(large)
  vim.cmd.edit(small)
  assert(vim.bo.modifiable and not vim.bo.readonly and vim.wo.foldenable)
end

local function actions()
  vim.cmd.enew()
  local win = api.nvim_get_current_win()
  local wins = #api.nvim_list_wins()
  vim.bo.readonly = true
  local before = fn.undotree().seq_cur
  refusal(function()
    invoke("uu")
  end, "writable")
  eq(wins, #api.nvim_list_wins())
  eq(false, vim.bo.modified)
  eq(before, fn.undotree().seq_cur)
  vim.bo.readonly = false
  vim.bo.modifiable = false
  refusal(function()
    invoke("uu")
  end, "writable")
  eq(wins, #api.nvim_list_wins())
  vim.bo.modifiable = true
  invoke("uu")
  assert(#api.nvim_list_wins() > wins)
  -- Let the native Undotree finish its scheduled first render before closing it.
  local rendered = false
  vim.schedule(function()
    rendered = true
  end)
  assert(vim.wait(500, function()
    return rendered
  end))
  api.nvim_set_current_win(win)
  vim.cmd("only!")
  invoke("tt")
  eq("terminal", vim.bo.buftype)
  local term = api.nvim_get_current_buf()
  vim.cmd.tabnew()
  invoke("tt")
  eq(term, api.nvim_get_current_buf())
  invoke("tt")
  assert(api.nvim_get_current_buf() ~= term)
  vim.cmd.tabclose()
  invoke("tt")
  eq(wins, #api.nvim_list_wins())
  assert(api.nvim_buf_is_valid(term))
  api.nvim_buf_delete(term, { force = true })
  invoke("tt")
  assert(api.nvim_get_current_buf() ~= term)
  invoke("tt")
  vim.cmd.edit(vim.env.HOME .. "/session.lua")
  local devon = require("devon")
  local close = devon.close_all
  local file = fn.stdpath("state") .. "/azalea/sessions/" .. fn.sha256(require("azalea.core.root").resolve()) .. ".vim"
  eq(0, fn.filereadable(file))
  devon.close_all = function()
    error("cleanup blocked")
  end
  refusal(function()
    invoke("ss")
  end, "cleanup")
  eq(0, fn.filereadable(file))
  devon.close_all = close
  invoke("ss")
  eq(1, fn.filereadable(file))

  -- Failed :source can leave a partial layout and leaked session options.
  local saved = fn.readfile(file)
  local so, siso = vim.o.scrolloff, vim.o.sidescrolloff
  vim.o.scrolloff, vim.o.sidescrolloff = 4, 5
  local function state()
    return {
      fn.winlayout(),
      api.nvim_get_current_win(),
      api.nvim_win_get_cursor(0),
      vim.o.scrolloff,
      vim.o.sidescrolloff,
      vim.o.shortmess,
      vim.v.this_session,
      vim.g.SessionLoad,
    }
  end
  local function blocked(token)
    local before = state()
    refusal(function()
      invoke("sl")
    end, token)
    eq(before, state())
    eq(saved, fn.readfile(file))
  end
  vim.cmd.vnew()
  vim.cmd.wincmd("p")
  api.nvim_buf_set_lines(0, 0, -1, false, { "-- draft" })
  api.nvim_win_set_cursor(0, { 1, 4 })
  blocked("session.lua")
  assert(vim.bo.modified and fn.filereadable(fn.expand("%:p")) == 0)
  eq("-- draft", fn.getline(1))
  vim.cmd.write()
  vim.cmd.wincmd("p")
  local draft = api.nvim_get_current_buf()
  api.nvim_buf_set_lines(draft, 0, -1, false, { "unnamed draft" })
  vim.cmd.hide()
  blocked("[No Name]")
  assert(vim.bo[draft].modified)
  eq({ "unnamed draft" }, api.nvim_buf_get_lines(draft, 0, -1, false))
  api.nvim_buf_set_name(draft, vim.env.HOME .. "/" .. ("long-name-"):rep(10) .. ".txt")
  blocked("Save buffer #" .. draft .. " first.")
  api.nvim_buf_delete(draft, { force = true })
  vim.o.scrolloff, vim.o.sidescrolloff = so, siso
  vim.cmd.enew()
  invoke("sl")
  assert(fn.expand("%:p"):match("/session.lua$"))
end

local function navigation()
  local fzf = require("fzf-lua")
  local original = {}
  local used, options
  for _, name in ipairs({ "files", "live_grep", "buffers", "blines", "treesitter", "lsp_document_symbols" }) do
    original[name] = fzf[name]
    fzf[name] = function(opts)
      used, options = name, opts
    end
  end
  local config = require("azalea.config").options
  local get_parser, get_query, get_clients = vim.treesitter.get_parser, vim.treesitter.query.get, vim.lsp.get_clients
  local function picker(key, name, dir, binaries)
    used = nil
    invoke(key)
    eq(name, used)
    eq(dir, options.cwd)
    eq(binaries.fzf, options.fzf_bin)
    if key == "ff" or key == "fg" then
      assert(options.cmd:find(key == "ff" and binaries.fd or binaries.rg, 1, true), options.cmd)
    end
  end
  local before = vim.env.PATH
  vim.cmd("only!")
  for i, ft in ipairs({ "lua", "txt" }) do
    local dir = vim.env.HOME .. "/project " .. i
    fn.mkdir(dir .. "/.git", "p")
    local tools = {}
    for _, name in ipairs({ "fzf", "rg", "fd" }) do
      tools[name] = dir .. "/" .. name
      assert(uv.fs_symlink(fn.exepath(name), tools[name]))
    end
    config.projects[dir] = { toolchains = tools }
    local file = dir .. "/src/a." .. ft
    write(file, "x = 1")
    local cwd = fn.getcwd()
    vim.cmd.enew()
    vim.cmd.lcd(fn.fnameescape(dir .. "/src"))
    picker("ff", "files", dir, tools)
    vim.cmd.lcd(fn.fnameescape(cwd))
    eq(cwd, require("azalea.core.root").resolve())
    local opened = false
    require("oil").open(dir .. "/src", {}, function()
      opened = true
    end)
    assert(vim.wait(2000, function()
      return opened
    end))
    eq("oil", vim.bo.filetype)
    eq(cwd, fn.getcwd())
    picker("fg", "live_grep", dir, tools)
    vim.cmd.edit(fn.fnameescape(file))
    picker("ff", "files", dir, tools)
    picker("fg", "live_grep", dir, tools)
    assert(vim.endswith(options.cmd, " -e"), "leading dash must be a pattern")
    picker("fb", "buffers", dir, tools)
    picker("fs", "blines", dir, tools)
    eq("Symbols (buffer fallback)> ", options.prompt)
    vim.treesitter.get_parser = function()
      return {
        lang = function()
          return "lua"
        end,
      }
    end
    vim.treesitter.query.get = function()
      error("invalid locals query")
    end
    picker("fs", "blines", dir, tools)
    vim.treesitter.query.get = function()
      return {}
    end
    picker("fs", "treesitter", dir, tools)
    vim.lsp.get_clients = function(opts)
      return opts.method == "textDocument/documentSymbol" and { {} } or {}
    end
    picker("fs", "lsp_document_symbols", dir, tools)
    vim.treesitter.get_parser, vim.treesitter.query.get, vim.lsp.get_clients = get_parser, get_query, get_clients
    tools.fzf = dir .. "/broken"
    used = nil
    refusal(function()
      invoke("fb")
    end, tools.fzf)
    eq(nil, used)
  end
  eq(before, vim.env.PATH)
  for name, f in pairs(original) do
    fzf[name] = f
  end
  eq("", fn.maparg("-", "n"))
  eq(2, fn.exists(":GrugFar"))
  assert(fn.maparg("<leader>j", "n", false, true).desc)
  eq("", fn.maparg("<leader>j", "x"))
  vim.cmd.enew()
  api.nvim_buf_set_lines(0, 0, -1, false, { "origin", "visible xyz" })
  api.nvim_win_set_cursor(0, { 1, 0 })
  api.nvim_feedkeys(vim.g.mapleader .. "jxy\r", "mx", false)
  assert(package.loaded.flash)
  eq({ 2, 8 }, api.nvim_win_get_cursor(0))
  local ignorecase, smartcase = vim.o.ignorecase, vim.o.smartcase
  vim.o.ignorecase, vim.o.smartcase = true, true
  api.nvim_buf_set_lines(0, 0, -1, false, { "origin", "a目标", "前 A目标" })
  api.nvim_win_set_cursor(0, { 1, 0 })
  api.nvim_feedkeys(vim.g.mapleader .. "jA目标\r", "mx", false)
  eq({ 3, #"前 " }, api.nvim_win_get_cursor(0))
  vim.o.ignorecase, vim.o.smartcase = ignorecase, smartcase
  -- When the next match is off-screen, Flash looks back for the nearest
  -- visible target before wrapping to the top of the buffer.
  local rows = fn["repeat"]({ "blank" }, 100)
  rows[2], rows[5], rows[99] = "target", "target", "target"
  api.nvim_buf_set_lines(0, 0, -1, false, rows)
  api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal! zt")
  api.nvim_win_set_cursor(0, { 9, 0 })
  vim.cmd.redraw()
  api.nvim_feedkeys(vim.g.mapleader .. "jtarget\r", "mx", false)
  eq({ 5, 0 }, api.nvim_win_get_cursor(0))
  assert(fn.maparg("<leader>?", "n", false, true).desc)
  assert(not package.loaded["which-key"])
  eq(2, fn.exists(":WhichKey"))
  local function popup()
    local lines = {}
    for _, win in ipairs(api.nvim_list_wins()) do
      local buf = api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "wk" then
        vim.list_extend(lines, api.nvim_buf_get_lines(buf, 0, -1, false))
      end
    end
    return table.concat(lines, "\n")
  end

  -- Wait for each scheduled redraw before queuing the next key.
  local function browse(steps)
    local getchar, screens = fn.getcharstr, {}
    fn.getcharstr = function(...)
      if select("#", ...) == 0 then
        local step = steps[#screens + 1]
        if step then
          vim.wait(2000, function()
            return popup():find(step[1], 1, true) ~= nil
          end)
        end
        screens[#screens + 1] = popup()
        api.nvim_feedkeys(vim.keycode(step and step[2] or "<Esc>"), "n", false)
      end
      return getchar(...)
    end
    api.nvim_feedkeys(vim.g.mapleader .. "?", "mx", false)
    fn.getcharstr = getchar
    eq(#steps, #screens)
    for i, step in ipairs(steps) do
      assert(screens[i]:find(step[1], 1, true), screens[i])
      assert(not screens[i]:find("[\128-\255]"), screens[i])
    end
    assert(vim.wait(2000, function()
      return popup() == ""
    end))
    return screens[1]
  end

  local menu = browse({
    { "+Find", "f" },
    { "Find files", "<BS>" },
    { "+Buffers", "<BS>" },
    { "Space > +Project", "<Esc>" },
  })
  assert(menu:find("Esc close", 1, true) and menu:find("Backspace back", 1, true), menu)
  assert(not menu:find("Git hunks", 1, true), menu)
  vim.keymap.set("n", "<leader>hp", function() end, { buffer = true, desc = "Preview hunk" })
  browse({ { "+Git hunks", "h" }, { "Preview hunk", "<Esc>" } })
  vim.keymap.del("n", "<leader>hp", { buffer = true })
  eq({}, require("which-key.config").options.triggers)
  eq("", fn.maparg("?", "n"))
  for _, key in ipairs({ "s", "S", "/", "f", "F", "t", "T", ";", "," }) do
    eq("", fn.maparg(key, "n"))
  end
  for key in ("adrfFhn"):gmatch(".") do
    assert(fn.maparg("gs" .. key, "n", false, true).desc, key)
  end
  api.nvim_buf_set_lines(0, 0, -1, false, { "keep this" })
  vim.api.nvim_feedkeys("0gsaiw)", "mx", false)
  eq("(keep) this", fn.getline(1))
  vim.api.nvim_feedkeys("0gsd)", "mx", false)
  eq("keep this", fn.getline(1))
  local buf = api.nvim_get_current_buf()
  vim.cmd.split()
  local count = #api.nvim_list_wins()
  local confirm, prompts = fn.confirm, 0
  fn.confirm = function(_, buttons, default)
    eq("&No\n&Yes", buttons)
    eq(1, default)
    prompts = prompts + 1
    return 1
  end
  invoke("bd")
  fn.confirm = confirm
  eq(1, prompts)
  assert(api.nvim_buf_is_valid(buf) and vim.bo[buf].modified)
  eq(count, #api.nvim_list_wins())
  vim.bo.modified = false
  invoke("bd")
  eq(count, #api.nvim_list_wins())
  assert(not vim.bo[buf].buflisted)
  vim.cmd("only!")
end

local function check_profile(case)
  local config = require("azalea.config")
  local opts = config.options
  eq(_G.start_path, vim.env.PATH)
  if case == "unprovisioned" or case == "missing_opt_in" then
    eq(false, vim.g.azalea_provisioned)
    assert(not package.loaded.lazy and not package.loaded.catppuccin)
    eq(1, #_G.notices)
    assert(_G.notices[1]:find("sh install.sh --install", 1, true))
    return
  end
  assert(vim.g.azalea_provisioned)
  local plugins = require("lazy.core.config").plugins
  local provider = plugins.catppuccin
  local rgb = _G.requested_rgb
  eq(rgb, vim.o.termguicolors)
  if case == "habamax" or case == "unknown" then
    assert(not provider and not package.loaded.catppuccin)
    eq(case == "habamax" and "habamax" or "default", vim.g.colors_name)
  else
    assert(provider and provider.lazy)
    eq(rgb, provider._.loaded ~= nil)
    local scheme = case == "latte" and "catppuccin-latte" or "catppuccin-mocha"
    eq(rgb and scheme or "default", vim.g.colors_name)
    local function check_links()
      local selection = api.nvim_get_hl(0, { name = "BlinkCmpMenuSelection", link = true })
      eq(vim.o.termguicolors, selection.link == "MiniStatuslineModeNormal")
      for name, target in pairs(require("azalea.ui").theme.highlights) do
        eq(target, vim.api.nvim_get_hl(0, { name = name, link = true }).link)
      end
    end
    check_links()
    local changes = 0
    api.nvim_create_autocmd("ColorScheme", {
      callback = function()
        changes = changes + 1
      end,
    })
    for i, enabled in ipairs({ rgb, not rgb, not rgb, rgb, rgb }) do
      vim.o.termguicolors = enabled
      eq(math.floor(i / 2), changes)
      eq(enabled and scheme or "default", vim.g.colors_name)
      check_links()
    end
  end
  if case == "syntax" or case == "nested" then
    eq("error", config.state)
    eq("error", config.diagnostics[1].level)
    eq(1, #_G.notices)
    assert(_G.notices[1]:find(config.diagnostics[1].message, 1, true))
    if case == "nested" then
      assert(_G.notices[1]:find("unknown.nested", 1, true))
    end
  elseif case == "mixed" then
    eq(3, #config.diagnostics)
    for _, d in ipairs(config.diagnostics) do
      eq("warn", d.level)
    end
    eq(1048576, opts.largefile.max_bytes)
    eq(500, opts.largefile.max_lines)
    eq(false, opts.features.mini_ai)
    eq("glyph", MiniIcons.config.style)
    eq(true, MiniStatusline.config.use_icons)
    local root = assert(uv.fs_realpath(vim.env.HOME))
    eq(nil, opts.projects[root].cpp_lsp)
    local resolve = require("azalea.core.toolchains").resolve
    eq("/bin/sh", resolve("git").path)
    eq("/bin/true", resolve("git", { root = root }).path)
    eq(_G.start_path, vim.env.PATH)
    return
  elseif case == "reader" then
    eq({}, config.diagnostics)
    eq("stacked", opts.browser.layout)
    eq("full", opts.browser.follow)
    eq("lsp", opts.browser.sources.cpp)
    eq({ "Function", "Field" }, opts.browser.kinds.cpp)
    eq("native", opts.navigation.gd)
    eq("enter", opts.completion.confirm)
    eq("extended", opts.keyhelp.level)
    eq(330, require("which-key.config").options.delay)
    local wk = require("which-key.config")
    assert(
      vim.wait(1000, function()
        return fn.maparg("<Space>", "n", false, true).desc == "which-key-trigger"
      end),
      vim.inspect(wk.triggers)
    )
    eq(1, #wk.triggers.mappings)
    assert(vim.tbl_isempty(wk.triggers.modes))
    assert(fn.maparg("<C-h>", "n") ~= "" and fn.maparg("<leader>we", "n") ~= "")
    local keys = {}
    for _, row in ipairs(require("azalea.ui.shortcuts").entries("minimal")) do
      keys[row[1]] = row[2]
    end
    eq(nil, keys["Space "])
    for _, key in ipairs({ "H", "J", "K", "L" }) do
      eq("Window " .. key:lower(), keys["<C-" .. key .. ">"])
    end
    assert(fn.maparg("-", "n", false, true).desc and not package.loaded.oil)
    api.nvim_feedkeys("-", "mx", false)
    assert(vim.wait(1500, function()
      return vim.bo.filetype == "oil"
    end))
    return
  elseif case == "future" then
    assert(opts.autoformat and opts.tools.octo and opts.features.mini_ai)
    assert(MiniAi and MiniPairs and MiniTabline and MiniNotify)
    assert(not plugins["octo.nvim"] and not plugins["mason.nvim"] and not plugins["leetcode.nvim"])
    assert(fn.maparg("<leader>cf", "n", false, true).callback)
    eq(1, #api.nvim_get_autocmds({ event = "BufWritePre", group = "AzaleaFormat" }))
    return
  else
    eq({}, config.diagnostics)
    if case == "absent" then
      eq("absent", config.state)
    end
  end
  eq("ascii", MiniIcons.config.style)
  eq(false, MiniStatusline.config.use_icons)
  eq(false, opts.autoformat)
  assert(not MiniAi and not MiniPairs and not MiniTabline and not MiniNotify)
  for _, hook in ipairs(api.nvim_get_autocmds({ event = "BufWritePre" })) do
    assert(hook.group_name ~= "AzaleaFormat")
  end
  eq(19, vim.tbl_count(opts.features))
  eq(3, vim.tbl_count(opts.tools))
  for _, switches in ipairs({ opts.features, opts.tools }) do
    for _, v in pairs(switches) do
      eq(false, v)
    end
  end
end

local function profiles()
  local launch = dofile(vim.env.AZALEA_ROOT .. "/tests/child.lua")
  local function run(name, profile, rgb)
    local err = launch("core", name, {
      profile = profile,
      rgb = rgb,
      unprovisioned = name == "unprovisioned",
      before = "_G.requested_rgb="
        .. tostring(rgb)
        .. "; _G.start_path=vim.env.PATH; _G.notices={}; vim.notify=function(msg) table.insert(notices,msg) end",
    })
    eq("", err)
  end
  for _, rgb in ipairs({ false, true }) do
    run("absent", nil, rgb)
    run("latte", 'return {colorscheme="catppuccin-latte"}', rgb)
    run("habamax", 'return {colorscheme="habamax"}', rgb)
  end
  run("unknown", 'return {colorscheme="azalea-missing"}', true)
  run("syntax", "return {", true)
  run("nested", "return require('unknown.nested')", true)
  run(
    "mixed",
    [[return {features="bad",largefile={max_lines=500,max_bytes=-1},icon_style="glyph",toolchains={git="/bin/sh"},projects={["~"]={cpp_lsp={server="clangd"},toolchains={git="/bin/true"}}}}]],
    true
  )
  run(
    "future",
    [[return {autoformat=true,features={mini_ai=true,mini_pairs=true,mini_tabline=true,mini_notify=true},tools={octo=true,leetcode=true,lazygit=true}}]],
    true
  )
  run(
    "reader",
    [[return {features={oil=true,window_keys=true},browser={layout="stacked",follow="full",sources={cpp="lsp"},kinds={cpp={"Function","Field"}}},navigation={gd="native"},keyhelp={auto_popup=true,delay=330,level="extended"},completion={confirm="enter"}}]],
    true
  )
  run("unprovisioned", nil, true)
  run("missing_opt_in", "return {features={mason=true}}", true)
end

if vim.env.AZALEA_SCENARIO then
  return check_profile(vim.env.AZALEA_SCENARIO)
end

statusline_preferences()
if vim.env.AZALEA_TEST_SUITE == "unit" then
  unit()
else
  assert(vim.g.azalea_provisioned)
  if vim.tbl_contains(vim.v.argv, ".") then
    eq("azalea_project", vim.bo.filetype)
    eq(0, fn.argc())
    assert(not package.loaded.oil)
    require("azalea.browser").close()
    vim.cmd.enew()
  end
  eq("", vim.o.mouse)
  eq("", vim.o.clipboard)
  eq("", vim.o.winborder)
  eq("buffers,curdir,folds,help,tabpages,winsize,winpos", vim.o.sessionoptions)
  eq(require("azalea.core.root").resolve(), vim.trim(fn.execute("AzaleaRoot")))
  assert(vim.o.undofile and vim.o.diffopt:find("inline:char", 1, true))
  clipboard()
  reading()
  dofile(vim.env.AZALEA_ROOT .. "/tests/reading_focus_spec.lua")
  actions()
  dofile(vim.env.AZALEA_ROOT .. "/tests/health_spec.lua")
  navigation()
  dofile(vim.env.AZALEA_ROOT .. "/tests/replace_spec.lua")
  profiles()
end
