local api = vim.api
local ui = require("azalea.ui")
local devon = require("devon")
local tests = vim.env.AZALEA_ROOT .. "/tests/"
local verify_ui = dofile(tests .. "base_ui_health.lua")
local health_report = dofile(tests .. "health_report.lua")
local scenario = vim.env.AZALEA_SCENARIO

local function health(disabled)
  local origin = api.nvim_get_current_win()
  local lines = health_report()
  verify_ui(lines, disabled)
  vim.cmd("bwipeout!")
  api.nvim_set_current_win(origin)
  return lines
end

local function theme(preset)
  assert(ui.theme == require("azalea.ui.theme"))
  assert(ui.theme.icons.preset == preset and devon.setup_opts.icons.preset == preset)
  assert(devon.setup_opts.help_key == "g?" and devon.setup_opts.border == "rounded" and vim.o.winborder == "")
  assert(next(ui.theme.highlights) and type(devon.setup_opts.on_status_change) == "function")
  for name, target in pairs(ui.theme.highlights) do
    assert(api.nvim_get_hl(0, { name = name, link = true }).link == target, name)
  end
end

assert(ui.initialized)
if scenario then
  assert(not ui["register_ui_" .. scenario])
  assert(vim.ui[scenario] == _G.original_adapter and ui[scenario .. "_adapter"] == nil)
  theme(scenario == "input" and "nerd" or "ascii")
  health(scenario == "input" and "mini.input" or "fzf-lua vim.ui.select")
  return
end
assert(ui.check_devon(devon))
assert(not devon.has("help") and not devon.has("yank"))
assert(not ui.check_devon({ api_level = 0, has = devon.has }))
for _, missing in ipairs(ui.REQUIRED_DEVON_FEATURES) do
  local valid, err = ui.check_devon({
    api_level = 1,
    has = function(name)
      return name ~= missing
    end,
  })
  assert(not valid and err:find(missing, 1, true))
end
local setup = devon.setup
devon.setup = function()
  error("configured Devon twice")
end
assert(ui.setup({ register_ui_input = false, register_ui_select = false }))
devon.setup = setup
assert(ui.register_ui_input and ui.register_ui_select)
theme("ascii")
assert(not vim.o.showmode and not vim.b.azalea_welcome)
assert(vim.diagnostic.config().float.border == "rounded")
local blink = require("blink.cmp.config").completion
assert(blink.menu.border == "rounded" and blink.documentation.window.border == "rounded")

local function statusline()
  local width = vim.o.columns
  vim.cmd.new(vim.env.HOME .. "/example.txt")
  assert(vim.wo.signcolumn == "yes" and vim.go.signcolumn == "auto")
  vim.wo[0][0].signcolumn = "no"
  api.nvim_exec_autocmds("BufWinEnter", { group = "AzaleaEditor", buffer = 0 })
  assert(vim.wo.signcolumn == "no")
  vim.o.columns = 114
  vim.b.gitsigns_head = "topic/100%f"
  local function render(status)
    return api.nvim_eval_statusline(status(), { maxwidth = vim.o.columns }).str
  end
  local wide = render(MiniStatusline.active)
  assert(wide:find("topic/100%f", 1, true) and wide:find("Col"), wide)
  vim.o.columns = 50
  local compact = render(MiniStatusline.active)
  assert(compact:find("example.txt", 1, true) and not compact:find("topic"), compact)
  -- Oil renames an open buffer using an absolute path, even below :lcd.
  vim.cmd.lcd(vim.env.HOME)
  local relative = "会议 记录/周报 %f$HOME.txt"
  api.nvim_buf_set_name(0, vim.env.HOME .. "/" .. relative)
  vim.o.columns = 66
  local renamed = render(MiniStatusline.active)
  assert(renamed:find(" " .. relative, 1, true), renamed)
  assert(not renamed:find("[Large]", 1, true))
  vim.b.azalea_largefile = true
  local win = api.nvim_get_current_win()
  vim.cmd("wincmd p")
  local inactive = api.nvim_eval_statusline(vim.go.statusline, { winid = win, maxwidth = 66 }).str
  assert(inactive:find(" " .. relative .. " [Large]", 1, true), inactive)
  assert(not render(MiniStatusline.active):find("[Large]", 1, true))
  api.nvim_set_current_win(win)
  vim.o.columns = 50
  vim.bo.modified = true
  local large = render(MiniStatusline.active)
  assert(large:find("周报 %f$HOME.txt[+] [Large]", 1, true) and not large:find("会议"), large)
  vim.bo.modified = false
  vim.bo.readonly = true
  local readonly = render(MiniStatusline.active)
  assert(readonly:find("[RO] [Large]", 1, true), readonly)
  vim.bo.readonly = false
  vim.b.azalea_largefile = nil
  vim.cmd("noautocmd file fugitive:///project/.git//0/src/example.txt")
  for _, status in ipairs({ MiniStatusline.active, MiniStatusline.inactive }) do
    local text = render(status)
    assert(text:find("Index  example.txt", 1, true) and not text:find("fugitive"), text)
  end
  vim.cmd("silent noautocmd 0file")
  vim.cmd("noautocmd setlocal filetype=aerial")
  assert(render(MiniStatusline.active):find("Outline"))
  vim.cmd([[noautocmd file oil:///project/100\%f/]])
  vim.cmd("noautocmd setlocal filetype=oil")
  assert(render(MiniStatusline.inactive):find("Files  100%f", 1, true))
  vim.o.columns = width
  vim.cmd.bwipeout({ bang = true })
end
statusline()
assert(vim.ui.input == MiniInput.ui_input and ui.select_adapter == vim.ui.select)
local lines = health()
for i, line in ipairs(lines) do
  if line:find("OK Base UI: devon.nvim", 1, true) then
    lines[i] = "- OK devon.nvim unrelated"
    break
  end
end
table.insert(lines, "- OK Base UI: devon status (devon.nvim api_level=1)")
assert(not pcall(verify_ui, lines))
table.insert(lines, "- OK Base UI: devon.nvim (api_level=1)")
table.insert(lines, "- WARNING Base UI: devon.nvim unavailable")
assert(not pcall(verify_ui, lines))

local launch = dofile(tests .. "child.lua")
for _, which in ipairs({ "input", "select" }) do
  launch("ui", which, {
    profile = which == "input" and 'return { icon_style="glyph" }' or nil,
    before = ([[
      _G.original_adapter=vim.ui.%s
      local ui = require("azalea.ui")
      local setup = ui.setup
      ui.setup = function() return setup({register_ui_%s=false}) end
    ]]):format(which, which):gsub("\n", " "),
  })
end

local function hover()
  local origin = api.nvim_get_current_win()
  vim.cmd.vsplit()
  local sibling = api.nvim_get_current_win()
  api.nvim_set_current_win(origin)
  local listeners = vim.on_key()
  local opts = { focus_id = "textDocument/hover" }
  local function open(format)
    local _, win = vim.lsp.util.open_floating_preview({ "Symbol documentation" }, format, opts)
    return win
  end
  local function escape()
    api.nvim_feedkeys("\27", "mxt", false)
    local done = false
    vim.schedule(function()
      done = true
    end)
    assert(vim.wait(1000, function()
      return done
    end))
  end
  local win = open("markdown")
  api.nvim_set_current_win(sibling)
  escape()
  assert(api.nvim_win_is_valid(win), "Esc in a second view of the source closed the hover")
  api.nvim_set_current_win(origin)
  local mapped = false
  vim.keymap.set("n", "<Esc>", function()
    mapped = true
  end, { buffer = true })
  escape()
  vim.keymap.del("n", "<Esc>", { buffer = true })
  assert(mapped and not api.nvim_win_is_valid(win), "Esc must dismiss the hover and preserve the user's mapping")
  assert(vim.on_key() == listeners)

  win = open("plaintext")
  assert(open("plaintext") == win and api.nvim_get_current_win() == win, "Repeated hover should focus it")
  escape()
  assert(not api.nvim_win_is_valid(win) and api.nvim_get_current_win() == origin)
  assert(vim.on_key() == listeners)
  api.nvim_win_close(open("markdown"), true)
  assert(vim.on_key() == listeners)
  local _, other = vim.lsp.util.open_floating_preview(
    { "Signature" },
    "plaintext",
    { focus_id = "textDocument/signatureHelp" }
  )
  escape()
  assert(api.nvim_win_is_valid(other) and vim.on_key() == listeners)
  api.nvim_win_close(other, true)
  api.nvim_win_close(sibling, true)
end
hover()

local function progress()
  local sink, notices = vim.notify, {}
  vim.notify = function(message, level)
    table.insert(notices, { message, level })
  end
  ui.notify("once", vim.log.levels.WARN)
  vim.notify = sink
  assert(vim.deep_equal(notices, { { "once", vim.log.levels.WARN } }) and ui.status() == "")
  local function progress_event(id, kind)
    api.nvim_exec_autocmds("LspProgress", {
      pattern = kind,
      group = "AzaleaProgress",
      data = { client_id = id, params = { token = 1, value = { kind = kind, title = "Indexing", percentage = 30 } } },
    })
  end
  progress_event(1, "begin")
  progress_event(2, "begin")
  assert(ui.status_segment():find("Indexing 30%%", 1, true) and #devon.status_items() == 2)
  progress_event(1, "end")
  assert(#devon.status_items() == 1)
  progress_event(2, "end")
  assert(ui.status() == "")
  ui.notify("Building", nil, { key = "azalea:build" })
  ui.notify(
    "50% done",
    nil,
    { key = "azalea:run", status = "running", percent = 50, title = "Tests", source = "workspace" }
  )
  local item = devon.status_items()[1]
  assert(item.key == "azalea:run" and item.percent == 50 and item.text == "50% done" and item.status == "running")
  assert(item.title == "Tests" and item.source == "workspace" and not item.done and type(item.updated_at) == "number")
  assert(ui.status():find("(+1)", 1, true) and ui.status_segment():find("50%% done", 1, true))
  local shown = api.nvim_eval_statusline(MiniStatusline.active(), { maxwidth = 180 }).str
  assert(shown:find("50% done", 1, true), shown)
  ui.notify("Done", nil, { key = "azalea:run", status = "success", clear_after_ms = 25 })
  assert(vim.wait(1000, function()
    return ui.status() == "Building"
  end))
  ui.notify("Done", nil, { key = "azalea:build", done = true, clear_after_ms = 0 })
  assert(ui.status() == "")
end
progress()

local fixture = dofile(tests .. "fixtures/standalone_console.lua")
dofile(tests .. "modal_spec.lua")

local function streaming()
  local client = fixture.open()
  client:show_log()
  local origin = client.windows.detail
  api.nvim_set_current_win(origin)
  local buf = api.nvim_get_current_buf()
  local seen, input
  vim.defer_fn(function()
    for n = 1, 40 do
      client.log:append("line " .. n .. "\n")
    end
    vim.defer_fn(function()
      seen = api.nvim_buf_line_count(buf) == 20 and api.nvim_buf_get_lines(buf, -2, -1, false)[1] == "line 40"
      api.nvim_input("ok<CR>")
    end, 60)
  end, 10)
  vim.ui.input({ prompt = "Streaming" }, function(value)
    input = value
  end)
  assert(seen and input == "ok" and api.nvim_get_current_win() == origin, "streaming during mini.input")
  client:destroy()
end
streaming()

local function select_item(origin, key, expected, idx, options)
  assert(api.nvim_get_current_win() == origin)
  local count, item, index, focus = 0
  local items = { "one", "two" }
  if expected == false then
    items[1] = false
  end
  vim.ui.select(items, options or { prompt = "Select" }, function(value, i)
    count, item, index = count + 1, value, i
    focus = api.nvim_get_current_win()
  end)
  local channel
  assert(
    vim.wait(3000, function()
      if
        vim.bo.buftype == "terminal" and table.concat(api.nvim_buf_get_lines(0, 0, -1, false)):find("two", 1, true)
      then
        channel = vim.b.terminal_job_id
        return channel ~= nil
      end
    end, 10),
    "fzf did not render"
  )
  vim.fn.chansend(channel, key)
  assert(
    vim.wait(3000, function()
      return count > 0
    end, 10),
    "missing selection callback"
  )
  vim.wait(40, function()
    return false
  end, 5)
  assert(count == 1 and item == expected and index == idx, vim.inspect({ count, item, index }))
  assert(focus == origin and api.nvim_get_current_win() == origin, "picker lost the detail pane")
end
local tools = require("azalea.config").options.toolchains
local marker = vim.env.HOME .. "/selected"
local literal, sibling = vim.env.HOME .. "/repo[1]", vim.env.HOME .. "/repo1"
vim.fn.mkdir(literal .. "/.git", "p")
vim.fn.mkdir(sibling)
tools.fzf = literal .. "/bound fzf"
assert(vim.uv.fs_symlink(vim.fn.exepath("fzf"), sibling .. "/bound fzf"))
vim.fn.writefile({ "#!/bin/sh", 'echo used >> "$HOME/selected"', 'exec fzf "$@"' }, tools.fzf)
assert(vim.uv.fs_chmod(tools.fzf, 448))
fixture.selftest(function(client)
  local origin = assert(client.windows.detail)
  api.nvim_set_current_win(origin)
  local shown = api.nvim_eval_statusline(MiniStatusline.active(), { maxwidth = 180 }).str
  assert(shown:find("Compiling", 1, true), shown)
  select_item(origin, "\r", "one", 1)
  select_item(origin, "\r", false, 1)
  select_item(origin, "\027", nil, nil)
  local utils = require("fzf-lua.utils")
  local version = utils.fzf_version
  utils.fzf_version = function(opts)
    assert(opts.fzf_bin == tools.fzf, "code action probed an unrelated fzf")
    return version(opts)
  end
  local action = { kind = "codeaction", prompt = "Action", format_item = tostring }
  select_item(origin, "\r", "one", 1, action)
  utils.fzf_version = version
  assert(action.kind == "codeaction")
end)
assert(ui.status() == "")
assert(#vim.fn.readfile(marker) >= 6, "missing bound fzf probes or launches")
-- Observe the provider after its real path expansion and version checks.
local core = require("fzf-lua.core")
local libuv = require("fzf-lua.libuv")
local expand = libuv.expand
local execute, picker = core.fzf_exec
core.fzf_exec = function(_, opts)
  picker = opts
end
vim.cmd.edit(literal .. "/test")
local files = vim.fn.maparg("<leader>ff", "n", false, true).callback
files()
assert(picker.cwd == literal and picker.fzf_bin == tools.fzf, vim.inspect({ picker.cwd, picker.fzf_bin }))
for _, key in ipairs({ "alt-h", "alt-i", "alt-f" }) do
  local current = picker
  picker.actions[key].fn({}, picker)
  assert(picker ~= current and picker.cwd == literal and picker.fzf_bin == tools.fzf, "wrong paths after " .. key)
end
-- Reload and resume may outlive the project or its executable. Neither
-- may substitute the matching sibling or a tool from PATH.
local config = require("fzf-lua.config")
local saved, notify = config.__resume_data, vim.notify
local current = picker
config.__resume_data = { opts = current, contents = current.cmd }
local function moved(path)
  local errors = {}
  vim.notify = function(message, level)
    if level == vim.log.levels.ERROR and message:find(path, 1, true) then
      table.insert(errors, message)
    end
  end
  assert(vim.uv.fs_rename(path, path .. ".moved"))
  current.actions["alt-h"].fn({}, current)
  assert(picker == current and #errors == 1, "flag toggle fell back after moving " .. path)
  core.fzf_resume()
  assert(current.cwd == literal and current.fzf_bin == tools.fzf and #errors == 2, "resume lost " .. path)
  assert(vim.uv.fs_rename(path .. ".moved", path))
end
moved(literal)
moved(tools.fzf)
config.__resume_data, vim.notify = saved, notify
assert(libuv.expand == expand)
core.fzf_exec = function()
  error("picker failed")
end
local ok, err = pcall(files)
core.fzf_exec = execute
assert(not ok and err:find("picker failed") and libuv.expand == expand)

local utils = require("fzf-lua.utils")
local report, rejected, cancellations = utils.error, false, 0
utils.error = function()
  rejected = true
end
tools.fzf = vim.env.HOME .. "/old"
vim.fn.writefile({ "#!/bin/sh", "echo 0.35.0" }, tools.fzf)
assert(vim.uv.fs_chmod(tools.fzf, 448))
vim.ui.select({ "item" }, {}, function(value, idx)
  assert(value == nil and idx == nil)
  cancellations = cancellations + 1
end)
utils.error = report
assert(rejected and cancellations == 1, "unsupported fzf did not finish the selection")

tools.fzf = vim.env.HOME .. "/missing"
local notices, nils, notify = 0, 0, vim.notify
vim.notify = function(msg)
  assert(msg:find(tools.fzf, 1, true))
  notices = notices + 1
end
vim.ui.select({ "test" }, {}, function(item, index)
  assert(item == nil and index == nil)
  nils = nils + 1
end)
vim.notify = notify
assert(notices == 1 and nils == 1)
assert(vim.v.errmsg == "", vim.v.errmsg)
