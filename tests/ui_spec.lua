local api = vim.api
local ui = require("azalea.ui")
local devon = require("devon")
local tests = vim.env.AZALEA_ROOT .. "/tests/"
local verify_ui = dofile(tests .. "base_ui_health.lua")
local health_report = dofile(tests .. "health_report.lua")
local scenario = vim.env.AZALEA_SCENARIO

local styles = { "powerline", "slant", "bubbles", "blocks" }
local widths = {
  17,
  24,
  35,
  39,
  40,
  50,
  54,
  59,
  60,
  64,
  65,
  66,
  74,
  75,
  76,
  79,
  80,
  89,
  90,
  99,
  100,
  114,
  116,
  124,
  154,
  268,
}
local padding = { Base = true, PanelAlt = true, DiagBg = true, Canvas = true }

local function eval(format, width, winid)
  return api.nvim_eval_statusline(format, { maxwidth = width or vim.o.columns, highlights = true, winid = winid })
end

local function parts(result)
  local result_parts = {}
  for i, hl in ipairs(result.highlights) do
    local next_hl = result.highlights[i + 1]
    -- start is a zero-based byte offset, including for multibyte text.
    local value = result.str:sub(hl.start + 1, next_hl and next_hl.start or #result.str)
    local suffix = hl.group:match("^AzaleaStatus(.+)$")
    if value ~= "" and not (padding[suffix] and value:match("^ +$")) then
      table.insert(result_parts, { group = hl.group, text = value })
    end
  end
  return result_parts
end

local function segment(result, suffix)
  for _, part in ipairs(parts(result)) do
    if part.group == "AzaleaStatus" .. suffix then
      return part.text
    end
  end
end

local function with_ambiwidth(value, run)
  local original = vim.o.ambiwidth
  local ok, err = xpcall(function()
    vim.o.ambiwidth = value
    run()
  end, debug.traceback)
  vim.o.ambiwidth = original
  assert(ok, err)
end

local function fitted(format, label)
  local result = eval(format)
  assert(
    not result.str:find("<", 1, true) and vim.deep_equal(parts(result), parts(eval(format, 500))),
    ("%s %s at %d columns: %s"):format(label, vim.o.ambiwidth, vim.o.columns, result.str)
  )
  return result
end

local function private_use(code)
  return (code >= 0xE000 and code <= 0xF8FF)
    or (code >= 0xF0000 and code <= 0xFFFFD)
    or (code >= 0x100000 and code <= 0x10FFFD)
end

local function has_private_use(text)
  for _, code in ipairs(vim.fn.str2list(text)) do
    if private_use(code) then
      return true
    end
  end
  return false
end

local function cold_file_icons(origin)
  local get_icon = MiniIcons.get
  local readfile, filereadable = vim.fn.readfile, vim.fn.filereadable
  local probes, lookups = 0, 0
  local resolved, fixture
  vim.fn.readfile = function(...)
    probes = probes + 1
    return readfile(...)
  end
  vim.fn.filereadable = function(...)
    probes = probes + 1
    return filereadable(...)
  end
  MiniIcons.get = function(category, name)
    local icon, hl, default = get_icon(category, name)
    if category == "file" then
      lookups = lookups + 1
      resolved = icon
    end
    return icon, hl, default
  end
  local function delete_fixture()
    api.nvim_set_current_buf(origin)
    api.nvim_buf_delete(fixture, { force = true })
    fixture = nil
  end
  local function check_redraw(name, expected)
    local before_probes, before_lookups = probes, lookups
    local buffers = #api.nvim_list_bufs()
    local result = eval(vim.go.statusline)
    assert(segment(result, "Filename") == name, result.str)
    assert(segment(result, "FileIcon") == expected, result.str)
    assert(probes == before_probes, name .. " probed the filesystem during redraw")
    assert(lookups == before_lookups, name .. " looked up a filename icon during redraw")
    assert(#api.nvim_list_bufs() == buffers, name .. " created a buffer during redraw")
  end
  local ok, err = xpcall(function()
    for _, name in ipairs({ "test.rules", "test.m4" }) do
      fixture = api.nvim_create_buf(false, false)
      api.nvim_buf_set_name(fixture, name)
      api.nvim_set_current_buf(fixture)
      assert(vim.bo.filetype == "" and vim.bo.buftype == "", name)

      local before_lookups = lookups
      check_redraw(name, nil)
      check_redraw(name, nil)
      assert(
        vim.wait(1000, function()
          return lookups > before_lookups
        end),
        name .. " did not resolve its scheduled icon"
      )
      assert(lookups == before_lookups + 1 and resolved and has_private_use(resolved), name)
      check_redraw(name, resolved .. " ")
      delete_fixture()
    end
  end, debug.traceback)
  MiniIcons.get, vim.fn.readfile, vim.fn.filereadable = get_icon, readfile, filereadable
  if fixture then
    delete_fixture()
  end
  assert(ok, err)
end

local function glyph_statusline()
  local config = require("azalea.config")
  local mini = MiniStatusline
  assert(config.options.icon_style == "glyph" and MiniIcons.config.style == "glyph" and mini.config.use_icons)
  assert(ui.statusline_active == mini.config.content.active)
  local buf = api.nvim_get_current_buf()
  local branch = "feature/会议-with-documentation-and-bookmarks"
  local ns = api.nvim_create_namespace("AzaleaGlyphStatuslineTest")
  local cwd = vim.fn.getcwd()
  vim.o.laststatus, vim.o.columns = 3, 268
  cold_file_icons(buf)
  vim.cmd.file(cwd .. "/src/document_reader.py")
  vim.cmd("noautocmd setlocal filetype=python")
  local use_icons = mini.config.use_icons
  mini.config.use_icons = false
  mini.active()
  local after = mini.config.use_icons
  mini.config.use_icons = use_icons
  assert(after == false, "statusline evaluation changed MiniStatusline.config.use_icons")
  vim.b.gitsigns_head = branch
  vim.diagnostic.set(ns, buf, { { lnum = 0, col = 0, message = "fixture", severity = vim.diagnostic.severity.ERROR } })
  assert(
    vim.wait(1000, function()
      return mini.section_diagnostics({}) ~= ""
    end),
    "diagnostics did not update"
  )

  local get_clients = vim.lsp.get_clients
  local function set_lsp(attached)
    -- Exercise Mini's own icon and attachment counter with a local client fixture.
    vim.lsp.get_clients = function(opts)
      return attached and opts and opts.bufnr == buf and { {} } or get_clients(opts)
    end
    api.nvim_exec_autocmds(attached and "LspAttach" or "LspDetach", { group = "MiniStatusline", buffer = buf })
    local updated = vim.wait(1000, function()
      return (mini.section_lsp({}) ~= "") == attached
    end)
    vim.lsp.get_clients = get_clients
    assert(updated, "LSP status did not update")
  end

  local geometry = {
    powerline = { "\u{e0b0}", "\u{e0b2}" },
    slant = { "\u{e0bc}", "\u{e0ba}" },
    bubbles = { "\u{e0b6}", "\u{e0b4}" },
  }
  local shape_glyphs = {}
  for _, glyphs in pairs(geometry) do
    for _, glyph in ipairs(glyphs) do
      shape_glyphs[glyph] = true
    end
  end
  local function check_geometry(result, expected)
    local actual = {}
    local open_cap, populated
    for _, part in ipairs(parts(result)) do
      local group = part.group:sub(#"AzaleaStatus" + 1)
      if group:match("^Cap") or (group:match("^Sep") and group ~= "Separator") then
        actual[#actual + 1] = { group, part.text }
        if part.text == geometry.bubbles[1] then
          assert(not open_cap, "nested bubble caps")
          open_cap, populated = group, false
        elseif part.text == geometry.bubbles[2] then
          assert(open_cap == group and populated, "orphaned or empty bubble cap")
          open_cap = nil
        end
      else
        populated = populated or open_cap ~= nil
        for glyph in pairs(shape_glyphs) do
          assert(not part.text:find(glyph, 1, true), "unhighlighted decoration in " .. result.str)
        end
      end
    end
    assert(not open_cap, "unclosed bubble cap")
    assert(vim.deep_equal(actual, expected), vim.inspect({ actual = actual, expected = expected }))
  end
  local function check_style(style, git, lsp)
    local format = mini.active()
    local result = fitted(format, style)
    local icon = MiniIcons.get("filetype", "python")
    assert(segment(result, "FileIcon") == icon .. " " and has_private_use(icon), result.str)
    assert(segment(result, "Filename") == "document_reader.py", result.str)
    assert(segment(result, "Progress") == "50% done", result.str)
    for name, expected in pairs({
      Git = git and mini.section_git({}) or false,
      Diagnostics = mini.section_diagnostics({}),
      Lsp = lsp and mini.section_lsp({}) or false,
    }) do
      local value = segment(result, name)
      assert((value or false) == expected and (not value or has_private_use(value)), name .. " " .. result.str)
    end

    local expected, shape = {}, geometry[style]
    if style == "bubbles" then
      local zones = { "ModeNormal" }
      if git then
        zones[#zones + 1] = "Alt"
      end
      vim.list_extend(zones, { "Panel", "Panel", "Diag" })
      if lsp then
        zones[#zones + 1] = "Panel"
      end
      zones[#zones + 1] = "Alt"
      for _, zone in ipairs(zones) do
        expected[#expected + 1] = { "Cap" .. zone, shape[1] }
        expected[#expected + 1] = { "Cap" .. zone, shape[2] }
      end
      assert(format:find("%#AzaleaStatusCanvas#%=", 1, true), format)
    elseif shape then
      expected = { { git and "SepModeNormalAlt" or "SepModeNormalPanel", shape[1] } }
      if git then
        expected[#expected + 1] = { "SepAltPanel", shape[1] }
      end
      expected[#expected + 1] = { "SepDiagPanel", shape[2] }
      expected[#expected + 1] = { lsp and "SepPanelDiag" or "SepAltDiag", shape[2] }
      if lsp then
        expected[#expected + 1] = { "SepAltPanel", shape[2] }
      end
    end
    check_geometry(result, expected)
  end

  ui.notify("50% done", nil, { key = "azalea:glyph-status" })
  with_ambiwidth("single", function()
    for _, style in ipairs(styles) do
      config.options.statusline.style = style
      vim.b.gitsigns_head = branch
      set_lsp(true)
      check_style(style, true, true)
      vim.b.gitsigns_head = nil
      set_lsp(false)
      check_style(style, false, false)
    end
  end)

  local highlights = require("azalea.ui.highlights")
  local apply = highlights.apply
  highlights.apply = function()
    error("statusline evaluation reapplied highlights")
  end
  local ok, err = xpcall(function()
    vim.b.gitsigns_head = branch
    set_lsp(true)
    for _, ambiwidth in ipairs({ "single", "double" }) do
      with_ambiwidth(ambiwidth, function()
        for _, style in ipairs(styles) do
          config.options.statusline.style = style
          for _, width in ipairs(widths) do
            vim.o.columns = width
            local result = fitted(mini.active(), style)
            if width < 65 then
              check_geometry(result, {})
              assert(not has_private_use(result.str), result.str)
            end
          end
        end
      end)
    end
  end, debug.traceback)
  highlights.apply = apply
  assert(ok, err)

  vim.b.gitsigns_head = nil
  ui.notify("", nil, { key = "azalea:glyph-status", done = true, clear_after_ms = 0 })
  vim.diagnostic.reset(ns, buf)
  set_lsp(false)
  local name = string.rep("a", 35) .. ".lua"
  api.nvim_buf_set_name(buf, cwd .. "/" .. name)
  vim.bo.modified, vim.bo.readonly, vim.b.azalea_largefile = true, true, true
  for _, style in ipairs(styles) do
    config.options.statusline.style = style
    vim.o.columns = 80
    assert(segment(eval(mini.active()), "FileIcon"), "file icon did not fit at 80 for " .. style)
    vim.o.columns = 65
    local result = fitted(mini.active(), style)
    assert(not segment(result, "FileIcon") and result.str:find(name .. "[+][RO] [Large]", 1, true), result.str)
  end
  vim.bo.modified, vim.bo.readonly, vim.b.azalea_largefile = false, false, nil

  vim.o.columns = 268
  vim.bo.filetype = "lua"
  assert(segment(eval(mini.active()), "FileIcon") == MiniIcons.get("filetype", "lua") .. " ")
  local function iconless(label)
    local result = eval(mini.active())
    assert(not segment(result, "FileIcon"), label .. " " .. result.str)
  end
  vim.b.azalea_welcome = true
  iconless("welcome")
  vim.b.azalea_welcome = nil
  for _, ft in ipairs({ "oil", "fugitive", "aerial" }) do
    vim.cmd("noautocmd setlocal filetype=" .. ft)
    iconless(ft)
  end
  vim.cmd("silent noautocmd 0file")
  vim.cmd("noautocmd setlocal filetype=")
  vim.cmd("noautocmd file fugitive:///project/.git//0/src/example.txt")
  iconless("Fugitive revision")
  vim.cmd("silent noautocmd 0file")
  iconless("unnamed")
  local scratch = api.nvim_create_buf(false, true)
  api.nvim_buf_set_name(scratch, "scratch.lua")
  api.nvim_set_current_buf(scratch)
  iconless("scratch")
  local terminal = api.nvim_create_buf(false, false)
  api.nvim_set_current_buf(terminal)
  api.nvim_open_term(terminal, {})
  iconless("terminal")
  api.nvim_set_current_buf(buf)
  vim.cmd.copen()
  iconless("quickfix")
  vim.cmd.cclose()
  vim.fn.setloclist(0, {}, " ", { items = { { bufnr = buf, lnum = 1, text = "fixture" } } })
  vim.cmd.lopen()
  iconless("location list")
end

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
if scenario == "glyph-statusline" then
  glyph_statusline()
  return
end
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

local function luminance(rgb)
  local total = 0
  for index, weight in ipairs({ 0.2126, 0.7152, 0.0722 }) do
    local channel = math.floor(rgb / 256 ^ (3 - index)) % 256 / 255
    local linear = channel <= 0.04045 and channel / 12.92 or ((channel + 0.055) / 1.055) ^ 2.4
    total = total + weight * linear
  end
  return total
end

local function terminal_rgb(index)
  if index < 16 then
    local ansi = {
      0x000000,
      0x800000,
      0x008000,
      0x808000,
      0x000080,
      0x800080,
      0x008080,
      0xC0C0C0,
      0x808080,
      0xFF0000,
      0x00FF00,
      0xFFFF00,
      0x0000FF,
      0xFF00FF,
      0x00FFFF,
      0xFFFFFF,
    }
    return ansi[index + 1]
  elseif index >= 232 then
    return (8 + 10 * (index - 232)) * 0x010101
  end
  local levels = { 0, 95, 135, 175, 215, 255 }
  local cube = index - 16
  return levels[math.floor(cube / 36) + 1] * 0x10000
    + levels[math.floor(cube / 6) % 6 + 1] * 0x0100
    + levels[cube % 6 + 1]
end

local function readable(name, surface, minimum)
  minimum = minimum or 4.5
  local hl = api.nvim_get_hl(0, { name = name, link = false, create = false })
  local bg = surface or hl
  local function check(fg, background, kind)
    assert(fg and background, name .. " missing " .. kind .. " colors")
    local a, b = luminance(fg), luminance(background)
    local ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
    assert(ratio >= minimum, ("%s %s contrast %.3f is below %.1f"):format(name, kind, ratio, minimum))
  end
  check(hl.fg, bg.bg, "RGB")
  assert(hl.ctermfg and bg.ctermbg, name .. " missing terminal colors")
  check(terminal_rgb(hl.ctermfg), terminal_rgb(bg.ctermbg), "terminal")
  return hl
end

local function adaptive_highlights()
  local highlights = require("azalea.ui.highlights")
  local apply = highlights.apply
  local original = api.nvim_get_hl(0, {})
  local scheme, background, rgb = vim.g.colors_name, vim.o.background, vim.o.termguicolors
  local observer = api.nvim_create_augroup("AzaleaTestColorScheme", { clear = true })
  local group = "AzaleaUiHighlights"
  local modes = { "Normal", "Insert", "Visual", "Replace", "Command", "Other" }
  local function get(name)
    return api.nvim_get_hl(0, { name = name, create = false })
  end
  local function status(suffix)
    return get("AzaleaStatus" .. suffix)
  end
  local function check_derived(theme_name)
    local panel, alt, diag, canvas = status("Base"), status("PanelAlt"), status("DiagBg"), status("Canvas")
    local function same_background(suffix, surface)
      local hl = status(suffix)
      assert(hl.bg == surface.bg and hl.ctermbg == surface.ctermbg, suffix .. " uses the wrong surface")
    end
    local function transition(suffix, from, to)
      local hl = status(suffix)
      assert(hl.fg == from.bg and hl.bg == to.bg, suffix .. " RGB transition")
      assert(hl.ctermfg == from.ctermbg and hl.ctermbg == to.ctermbg, suffix .. " 256-color transition")
      if vim.startswith(suffix, "Cap") then
        local label = theme_name .. " " .. suffix
        assert(hl.fg ~= hl.bg, label .. " matches the RGB canvas")
        assert(terminal_rgb(hl.ctermfg) ~= terminal_rgb(hl.ctermbg), label .. " matches the 256-color canvas")
      end
    end
    same_background("Filename", panel)
    for _, suffix in ipairs({ "Location", "Hint", "Git" }) do
      same_background(suffix, alt)
    end
    same_background("Diagnostics", diag)
    assert(alt.bg ~= panel.bg and terminal_rgb(alt.ctermbg) ~= terminal_rgb(panel.ctermbg), "alternate panel")
    assert(diag.bg ~= panel.bg and terminal_rgb(diag.ctermbg) ~= terminal_rgb(panel.ctermbg), "diagnostic panel")
    assert(diag.bg ~= alt.bg and terminal_rgb(diag.ctermbg) ~= terminal_rgb(alt.ctermbg), "diagnostic alternate panel")
    assert(canvas.bg and canvas.ctermbg, "missing Canvas background")

    transition("SepAltPanel", alt, panel)
    transition("SepDiagPanel", diag, panel)
    transition("SepPanelDiag", panel, diag)
    transition("SepAltDiag", alt, diag)
    transition("CapPanel", panel, canvas)
    transition("CapAlt", alt, canvas)
    transition("CapDiag", diag, canvas)
    local rgb_pairs, terminal_pairs = {}, {}
    for _, mode in ipairs(modes) do
      local name = "AzaleaStatusMode" .. mode
      local hl = readable(name)
      assert(hl.bold == true and hl.cterm and hl.cterm.bold == true, name .. " must be bold")
      transition("SepMode" .. mode .. "Panel", hl, panel)
      transition("SepMode" .. mode .. "Alt", hl, alt)
      transition("CapMode" .. mode, hl, canvas)
      local function unique(pairs, fg, bg, base, flank, kind)
        local key = fg .. "/" .. bg
        local label = theme_name .. " " .. mode .. " " .. kind
        assert(not pairs[key], label .. " repeats " .. (pairs[key] or "") .. " colors")
        assert(bg ~= base and bg ~= flank, label .. " uses a panel background")
        pairs[key] = mode
      end
      unique(rgb_pairs, hl.fg, hl.bg, panel.bg, alt.bg, "RGB")
      unique(
        terminal_pairs,
        terminal_rgb(hl.ctermfg),
        terminal_rgb(hl.ctermbg),
        terminal_rgb(panel.ctermbg),
        terminal_rgb(alt.ctermbg),
        "256-color"
      )
    end
    for name, hl in pairs(api.nvim_get_hl(0, {})) do
      if vim.startswith(name, "AzaleaStatus") then
        assert(hl.fg and hl.bg and hl.ctermfg and hl.ctermbg, name .. " missing explicit colors")
        assert(hl.nocombine == true and hl.cterm and hl.cterm.nocombine == true, name .. " may inherit StatusLine")
        for _, attr in ipairs({ "reverse", "italic", "standout" }) do
          assert(not hl[attr] and not hl.cterm[attr], name .. " inherited " .. attr)
        end
        local suffix = name:sub(#"AzaleaStatus" + 1)
        if not vim.startswith(suffix, "Cap") and (suffix == "Separator" or not vim.startswith(suffix, "Sep")) then
          readable(name, nil, suffix == "Separator" and 2 or 4.5)
        end
      end
    end
    -- nvim_get_hl omits attributes set to false.
    for _, suffix in ipairs({
      "Logo",
      "Title",
      "Version",
      "Rule",
      "Key",
      "Action",
      "TreeLeaf",
      "TreeTrunk",
      "Petal",
      "WellRim",
      "WellWall",
      "Horizon",
    }) do
      local name = "AzaleaWelcome" .. suffix
      local hl = readable(name, canvas, (suffix == "Rule" or suffix == "Horizon") and 2 or 4.5)
      assert(hl.bg == nil and hl.ctermbg == nil, name .. " must keep a transparent background")
      for _, attr in ipairs({ "reverse", "italic" }) do
        assert(not hl[attr] and not (hl.cterm and hl.cterm[attr]), name .. " inherited " .. attr)
      end
    end
  end
  local function synthetic(bg, palette, label)
    vim.cmd("noautocmd set background=" .. bg)
    for _, name in ipairs({
      "Normal",
      "StatusLine",
      "StatusLineNC",
      "CursorLine",
      "NormalFloat",
      "Cursor",
      "Comment",
      "Function",
      "String",
      "Statement",
      "Special",
      "Title",
      "DiagnosticError",
      "ErrorMsg",
      "DiagnosticWarn",
      "DiagnosticInfo",
      "DiagnosticHint",
      "DiagnosticOk",
      "PmenuSel",
      "Visual",
    }) do
      api.nvim_set_hl(0, name, palette[name] or {})
    end
    vim.g.colors_name = nil
    for _, suffix in ipairs({ "Logo", "Title" }) do
      api.nvim_set_hl(0, "AzaleaWelcome" .. suffix, { italic = true })
    end
    apply()
    check_derived(label or "synthetic " .. bg)
  end
  local function panel(expected_rgb, expected_cterm)
    local hl = status("Filename")
    assert(hl.bg == expected_rgb and hl.ctermbg == expected_cterm, "unexpected file panel")
  end
  local function channels(color)
    return math.floor(color / 65536), math.floor(color / 256) % 256, color % 256
  end
  local function hue(fg, source, minimum, label)
    local r, g, b = channels(fg)
    local sr, sg, sb = channels(source)
    local chroma = math.max(r, g, b) - math.min(r, g, b)
    assert(chroma >= minimum, label .. " lost foreground chroma")
    local x, y, z = r - g, g - b, b - r
    local sx, sy, sz = sr - sg, sg - sb, sb - sr
    local alignment = (x * sx + y * sy + z * sz) / math.sqrt((x ^ 2 + y ^ 2 + z ^ 2) * (sx ^ 2 + sy ^ 2 + sz ^ 2))
    assert(alignment >= 0.70, ("%s hue alignment %.3f"):format(label, alignment))
  end
  local function alola(label, bg, palette, indices)
    local fixtures = {
      { "String", "StatusModeInsert", "WelcomeTreeLeaf" },
      { "Statement", "StatusModeVisual" },
      { "DiagnosticError", "StatusModeReplace", "WelcomePetal" },
      { "DiagnosticWarn", "StatusModeCommand" },
      { "DiagnosticInfo", "StatusModeOther", "WelcomeWellRim" },
    }
    for i, fixture in ipairs(fixtures) do
      palette[fixture[1]] = { fg = terminal_rgb(indices[i]), ctermfg = indices[i] }
    end
    local matching
    for _, background in ipairs({ bg, bg == "dark" and "light" or "dark" }) do
      synthetic(background, palette, label .. " " .. background)
      local derived = {}
      for i, fixture in ipairs(fixtures) do
        local source = terminal_rgb(indices[i])
        local r, g, b = channels(source)
        for j = 2, #fixture do
          local name = "Azalea" .. fixture[j]
          local hl = get(name)
          local minimum = j == 2 and math.min(32, 0.35 * (math.max(r, g, b) - math.min(r, g, b))) or 8
          hue(hl.fg, source, minimum, label .. " " .. name .. " RGB")
          hue(terminal_rgb(hl.ctermfg), source, minimum, label .. " " .. name .. " 256-color")
          derived[name] = hl
        end
      end
      if matching then
        assert(vim.deep_equal(derived, matching), label .. " colors depend on mismatched background")
      end
      matching = derived
    end
  end
  local ok, err = xpcall(function()
    alola("synthetic Alola Sun", "light", {
      Normal = { fg = "#0F2F4B", bg = "#EEE9DF", ctermfg = 236, ctermbg = 255 },
      StatusLine = { fg = "#0F2F4B", bg = "#E0E2DB", ctermfg = 236, ctermbg = 253 },
      Cursor = { fg = "#EEE9DF", bg = "#A83820", ctermfg = 255, ctermbg = 124 },
    }, { 23, 125, 88, 58, 24 })
    panel(0xE0E2DB, 253)
    local mode = get("AzaleaStatusModeNormal")
    assert(mode.bg ~= 0xA83820 and mode.ctermbg ~= 124, "normal mode inherited Cursor")
    assert(mode.ctermfg == 236 and mode.ctermbg == 250, "unexpected synthetic Alola Sun normal mode")

    alola("synthetic Alola Moon", "dark", {
      Normal = { fg = "#F2EFE2", bg = "#20252D", ctermfg = 230, ctermbg = 237 },
      StatusLine = { fg = "#F2EFE2", bg = "#171B22", ctermfg = 230, ctermbg = 236 },
    }, { 115, 183, 217, 222, 117 })
    panel(0x171B22, 236)

    synthetic("dark", {
      Normal = { ctermfg = 230, ctermbg = 237 },
      StatusLine = { ctermfg = 230, ctermbg = 236 },
    })
    assert(readable("AzaleaStatusFilename").ctermbg == 236)

    synthetic("dark", {
      Normal = { ctermfg = 230, ctermbg = 238 },
      StatusLine = { ctermfg = 230, ctermbg = 235 },
    }, "synthetic indexed Normal 238 / StatusLine 235")

    for _, bg in ipairs({ "dark", "light" }) do
      vim.o.background = bg
      vim.cmd.colorscheme("default")
      assert(vim.o.background == bg and vim.g.colors_name == "default")
      readable("AzaleaStatusFilename")
      check_derived("default " .. bg)
    end

    local dark = { fg = "#F2EFE2", bg = "#20252D" }
    synthetic("dark", { Normal = dark, StatusLine = { cterm = { reverse = true } } })
    local reversed = readable("AzaleaStatusFilename")
    assert(luminance(terminal_rgb(reversed.ctermbg)) > luminance(terminal_rgb(reversed.ctermfg)))

    synthetic("dark", { Normal = dark, StatusLine = { fg = "#E2DED5", bg = "#343840" } })
    for _, suffix in ipairs({ "Filename", "Location", "ModeNormal" }) do
      local hl = readable("AzaleaStatus" .. suffix)
      assert(hl.ctermfg >= 16 and hl.ctermfg <= 255 and hl.ctermbg >= 16 and hl.ctermbg <= 255, suffix)
    end

    synthetic("dark", {
      Normal = { fg = "#F2EFE2", bg = "#20252D", ctermfg = 230, ctermbg = 235 },
      StatusLine = { fg = "#F2EFE2", bg = "#343840", ctermfg = 230, ctermbg = 237 },
      Comment = { fg = "#383C44", ctermfg = 237 },
      Function = { fg = "#252A32", ctermfg = 235 },
    })
    readable("AzaleaStatusGit")
    readable("AzaleaStatusDir")
    readable("AzaleaWelcomeKey", get("Normal"))

    vim.cmd.colorscheme("habamax")
    local bar, canvas = readable("AzaleaStatusFilename"), get("Normal")
    assert(luminance(bar.bg) > luminance(canvas.bg) and luminance(bar.fg) < luminance(bar.bg))
    check_derived("habamax")

    vim.o.termguicolors = true
    for _, flavor in ipairs({ "catppuccin-mocha", "catppuccin-latte" }) do
      -- Capture the scheme and plugin definitions before Azalea derives its own groups.
      highlights.apply = function() end
      vim.cmd.colorscheme(flavor)
      highlights.apply = apply
      assert(vim.g.colors_name == flavor and vim.o.termguicolors)
      local plugin_groups = {}
      for name, hl in pairs(api.nvim_get_hl(0, {})) do
        if name:match("^MiniStatusline") or name:match("^Devon") or name == "BlinkCmpMenuSelection" then
          plugin_groups[name] = hl
        end
      end
      assert(plugin_groups.MiniStatuslineModeNormal)
      assert(plugin_groups.BlinkCmpMenuSelection.link == "MiniStatuslineModeNormal")
      apply()
      for name, hl in pairs(plugin_groups) do
        assert(vim.deep_equal(get(name), hl), flavor .. " changed " .. name)
      end
      theme("ascii")
      check_derived(flavor)
    end

    local changes = 0
    api.nvim_create_autocmd("ColorScheme", {
      group = observer,
      callback = function()
        changes = changes + 1
      end,
    })
    local before_bg, before_rgb = vim.o.background, vim.o.termguicolors
    apply()
    assert(vim.o.background == before_bg and vim.o.termguicolors == before_rgb and changes == 0)

    highlights.setup()
    highlights.setup()
    local events = {}
    for _, autocmd in ipairs(api.nvim_get_autocmds({ group = group })) do
      events[#events + 1] = autocmd.event .. " " .. autocmd.pattern
    end
    table.sort(events)
    assert(vim.deep_equal(events, { "ColorScheme *", "OptionSet background", "OptionSet termguicolors" }))
    local function check_refresh(event, match, trigger)
      local refreshed = false
      highlights.apply = function()
        refreshed = refreshed or vim.fn.expand("<amatch>") == match
        apply()
      end
      api.nvim_set_hl(0, "AzaleaStatusFilename", {})
      trigger()
      highlights.apply = apply
      assert(refreshed and get("AzaleaStatusFilename").fg, event .. " did not derive highlights")
    end
    check_refresh("ColorScheme", "habamax", function()
      vim.cmd.colorscheme("habamax")
    end)
    check_refresh("OptionSet termguicolors", "termguicolors", function()
      vim.o.termguicolors = not vim.o.termguicolors
    end)
    check_refresh("OptionSet background", "background", function()
      vim.o.background = vim.o.background == "dark" and "light" or "dark"
    end)
  end, debug.traceback)
  highlights.apply = apply
  api.nvim_del_augroup_by_id(observer)
  vim.o.termguicolors = rgb
  vim.o.background = background
  vim.cmd.colorscheme(scheme or "default")
  vim.g.colors_name = scheme
  for name, hl in pairs(api.nvim_get_hl(0, {})) do
    if not vim.deep_equal(hl, original[name] or {}) then
      api.nvim_set_hl(0, name, original[name] or {})
    end
  end
  assert(ok, err)
end
adaptive_highlights()

local function statusline_layout()
  local mini = MiniStatusline
  local config = require("azalea.config")
  local style = config.options.statusline.style
  assert(config.options.icon_style == "ascii" and MiniIcons.config.style == "ascii" and not mini.config.use_icons)
  local reading = require("azalea.reading")
  local context, lsp = reading.context, mini.section_lsp
  local columns, laststatus, statusline_winid = vim.o.columns, vim.o.laststatus, vim.g.statusline_winid
  local origin = api.nvim_get_current_win()
  local original_buf = api.nvim_win_get_buf(origin)
  local view = vim.fn.winsaveview()
  local existing = {}
  for _, b in ipairs(api.nvim_list_bufs()) do
    existing[b] = true
  end
  local buf = api.nvim_create_buf(false, false)
  local ns = api.nvim_create_namespace("AzaleaStatuslineTest")
  local list_windows = {}
  local split
  local name = "document_reader.cpp"
  local path = "src/library/navigation/" .. name
  local branch = "feature/navigation-with-documentation-and-bookmarks"
  local symbol = "net::Socket::read"
  local jobs = { "azalea:test-status-build", "azalea:test-status-run" }
  local function right_group(result, suffix, expected)
    local first, last = result.str:find(expected, 1, true)
    assert(first and segment(result, suffix) == expected, ("%s missing %s: %s"):format(suffix, expected, result.str))
    for i, hl in ipairs(result.highlights) do
      local next_hl = result.highlights[i + 1]
      if hl.start < last and (not next_hl or next_hl.start >= first) then
        for _, group in ipairs(hl.groups or { hl.group }) do
          assert(not group:match("^AzaleaStatusMode"), expected .. " inherited a mode highlight")
        end
      end
    end
  end
  local function rename(relative)
    api.nvim_buf_set_name(buf, vim.fn.getcwd() .. "/" .. relative)
  end
  local function status_label(win, expected)
    vim.g.statusline_winid = win
    local active = eval(mini.active(), nil, win)
    local inactive = eval(mini.inactive(), nil, win)
    local flags = api.nvim_eval_statusline("%m%r", { winid = win }).str
    assert(segment(active, "Filename") == expected, active.str)
    assert(vim.trim(inactive.str) == expected .. flags, inactive.str)
    vim.g.statusline_winid = nil
  end
  local budgets = {}
  local function record_budget(budget)
    table.insert(budgets, budget)
  end
  local ok, err = xpcall(function()
    api.nvim_win_set_buf(origin, buf)
    api.nvim_buf_set_lines(buf, 0, -1, false, { "// Statusline fixture" })
    vim.bo.modified = false
    vim.g.statusline_winid = nil
    vim.o.laststatus = 3
    status_label(origin, "[No Name]")
    vim.bo.buftype = "nofile"
    status_label(origin, "[Scratch]")
    vim.bo.buftype = ""
    rename(path)
    reading.context = function(budget)
      record_budget(budget)
      for _, item in ipairs({ symbol, "Socket::read", "read" }) do
        if vim.fn.strdisplaywidth(item) <= budget then
          return item
        end
      end
      return ""
    end
    for _, width in ipairs({ 40, 50, 54, 66, 80, 100, 114, 116, 124, 268 }) do
      vim.o.columns = width
      vim.b.gitsigns_head = width == 116 and branch .. "-v03" or branch
      local format = mini.active()
      local result = eval(format)
      assert(segment(result, "Filename") == name, ("%d columns: %s"):format(width, result.str))
      assert(segment(result, "ModeNormal") == (width < 76 and " N " or " Normal "), result.str)
      right_group(result, "Location", width < 90 and "1:1" or "Ln 1, Col 1")
      assert(
        vim.deep_equal(parts(result), parts(eval(format, 500))),
        "Neovim truncated at " .. width .. ": " .. result.str
      )
      local git = segment(result, "Git")
      if width < 100 then
        assert(not git, result.str)
      elseif width < 268 then
        assert(git and git:find("...", 1, true) and vim.fn.strdisplaywidth(git) <= math.floor(width * 0.22), result.str)
      end
      if width < 65 then
        assert(not segment(result, "Dir") and not result.str:find("Socket", 1, true), result.str)
      else
        local expected = ({ [66] = ".../", [80] = ".../navigation/" })[width] or "src/library/navigation/"
        assert(segment(result, "Dir") == expected, result.str)
      end
      if width < 80 then
        assert(not segment(result, "Context"), result.str)
      end
      if width == 116 or width == 268 then
        assert(result.str:find(path, 1, true) and segment(result, "Context") == symbol, result.str)
        assert(not result.str:find("<cument_reader.cpp", 1, true), result.str)
      end
      if width == 268 then
        assert(git == "Git " .. branch, result.str)
      end
    end

    vim.o.columns = 100
    rename("project_sources/" .. path)
    vim.b.gitsigns_head = nil
    local long_path = eval(mini.active())
    local dir = segment(long_path, "Dir")
    assert(dir and vim.startswith(dir, ".../"), long_path.str)
    assert(vim.fn.strdisplaywidth(dir .. segment(long_path, "Filename")) <= 45, long_path.str)
    assert(segment(long_path, "Filename") == name and segment(long_path, "Context") == symbol, long_path.str)
    rename(path)

    vim.o.columns = 50
    for _, flags in ipairs({
      { modified = true, text = "[+]" },
      { readonly = true, text = "[RO]" },
      { large = true, text = " [Large]" },
      { readonly = true, large = true, text = "[RO] [Large]" },
      { locked = true, text = "[-]" },
      { locked = true, modified = true, text = "[+-]" },
    }) do
      vim.bo.modified = flags.modified == true
      vim.bo.readonly = flags.readonly == true
      vim.bo.modifiable = not flags.locked
      vim.b.azalea_largefile = flags.large
      local result = eval(mini.active())
      assert(result.str:find(name .. flags.text, 1, true), result.str)
      assert(segment(result, "Filename") == name, result.str)
    end
    vim.bo.modified, vim.bo.readonly, vim.bo.modifiable, vim.b.azalea_largefile = false, false, true, nil

    vim.o.columns = 66
    local relative = "会议 记录/周报 %f$HOME.txt"
    rename(relative)
    local renamed = eval(mini.active())
    assert(renamed.str:find(relative, 1, true) and segment(renamed, "Filename") == "周报 %f$HOME.txt", renamed.str)
    vim.o.columns = 114
    vim.b.gitsigns_head = "topic/100%f"
    local percent = eval(mini.active())
    assert(segment(percent, "Git") == "Git topic/100%f", percent.str)
    right_group(percent, "Location", "Ln 1, Col 1")
    vim.o.columns = 124
    rename("scope.cpp")
    vim.b.gitsigns_head = branch
    assert(segment(eval(mini.active()), "Context") == symbol)

    vim.o.columns = 268
    local literal = "会议 é %f %#Error# %= $HOME"
    local basename = literal .. ".cpp"
    rename("src/" .. basename)
    vim.b.gitsigns_head = literal
    local escaped = eval(mini.active())
    assert(escaped.str:find("src/" .. basename, 1, true), escaped.str)
    assert(segment(escaped, "Filename") == basename and segment(escaped, "Git") == "Git " .. literal, escaped.str)
    assert(segment(escaped, "Dir") == "src/", escaped.str)
    -- Allow the Unicode path and branch while checking the renderer's decorations.
    for _, part in ipairs(parts(escaped)) do
      local text = part.group == "AzaleaStatusGit" and part.text:gsub(vim.pesc(literal) .. "$", "") or part.text
      if part.group ~= "AzaleaStatusFilename" then
        assert(not has_private_use(text) and not text:find("[^ -~]"), vim.inspect(part))
      end
    end
    for _, hl in ipairs(escaped.highlights) do
      assert(hl.group ~= "Error" and not vim.tbl_contains(hl.groups or {}, "Error"), escaped.str)
    end

    rename(path)
    vim.o.columns = 154
    reading.context = function(budget)
      record_budget(budget)
      return ""
    end
    local function measure()
      budgets = {}
      local result = eval(mini.active())
      assert(#budgets == 1 and budgets[1] > 0, vim.inspect(budgets))
      assert(not result.str:find(" | ", 1, true) and not segment(result, "Separator"), result.str)
      return budgets[1], result
    end
    vim.b.gitsigns_head = nil
    local plain_budget = measure()
    vim.b.gitsigns_head = branch
    local git_budget = measure()
    assert(git_budget < plain_budget, "Git did not reduce the reading context budget")
    ui.notify("Building", nil, { key = jobs[1] })
    ui.notify("Indexing source", nil, { key = jobs[2] })
    local progress_budget = measure()
    assert(progress_budget < git_budget, "progress did not reduce the reading context budget")
    vim.diagnostic.set(
      ns,
      buf,
      { { lnum = 0, col = 0, severity = vim.diagnostic.severity.ERROR, message = "fixture" } }
    )
    assert(
      vim.wait(1000, function()
        return mini.section_diagnostics({}) ~= ""
      end),
      "diagnostics did not update"
    )
    local diagnostic_budget = measure()
    assert(diagnostic_budget < progress_budget, "diagnostics did not reduce the reading context budget")

    mini.section_lsp = function()
      return "LSP +"
    end
    ui.notify("50% done", nil, { key = jobs[2] })
    vim.o.columns = 268
    local combined = eval(mini.active())
    assert(segment(combined, "Progress") == "50% done (+1)", combined.str)
    assert(segment(combined, "Diagnostics") == "Diag E1" and segment(combined, "Lsp") == "LSP +", combined.str)
    assert(not combined.str:find("%c") and not combined.str:find("%%", 1, true), combined.str)
    local format = mini.active()
    for _, badge in ipairs({ "Git", "Location", "Diagnostics" }) do
      local surface = badge == "Diagnostics" and "DiagBg" or "PanelAlt"
      local prefix = "%#AzaleaStatus" .. surface .. "# "
      assert(format:find(prefix .. "%#AzaleaStatus" .. badge .. "#", 1, true), format)
      assert(format:find(segment(combined, badge) .. prefix, 1, true), format)
    end
    for _, ambiwidth in ipairs({ "single", "double" }) do
      with_ambiwidth(ambiwidth, function()
        for _, width in ipairs(widths) do
          vim.o.columns = width
          config.options.statusline.style = "blocks"
          local flat = mini.active()
          for _, candidate in ipairs(styles) do
            config.options.statusline.style = candidate
            local actual = mini.active()
            assert(actual == flat, ("ASCII changed for %s at %d columns"):format(candidate, width))
            local result = fitted(actual, "ASCII " .. candidate)
            assert(not has_private_use(result.str) and not result.str:find("[^ -~]"), result.str)
          end
        end
      end)
    end
    config.options.statusline.style = style

    rename("a.cpp")
    local warn = { lnum = 0, col = 0, severity = vim.diagnostic.severity.WARN, message = "warning" }
    local diagnostics = vim.diagnostic.get(buf, { namespace = ns })
    vim.list_extend(diagnostics, { warn, vim.tbl_extend("force", warn, { col = 1 }) })
    vim.diagnostic.set(ns, buf, diagnostics)
    assert(vim.wait(1000, function()
      return mini.section_diagnostics({ trunc_width = 60 }) == "Diag E1 W2"
    end))
    vim.o.columns = 90
    local concurrent = eval(mini.active())
    assert(segment(concurrent, "Progress") == "50% done (+1)", concurrent.str)
    assert(segment(concurrent, "Diagnostics") == "Diag E1 W2", concurrent.str)

    -- With " N ", "a.cpp", and "1:1", 17 cells precede the progress budget.
    for _, case in ipairs({
      { "a", { "", "a", "a>", "a>", "a>", "a>", "a (+1)", "a (+1)" } },
      { "Indexing", { "", "I", "I>", "In>", "Ind>", "Inde>", "Index>", "I> (+1)" } },
      { "编译中", { "", "", "编", "编>", "编>", "编译>", "编译>", "编译中>" } },
    }) do
      ui.notify(case[1], nil, { key = jobs[2] })
      for budget = 0, 7 do
        vim.o.columns = 17 + budget
        local result = eval(mini.active())
        local fitted = segment(result, "Progress") or ""
        assert(fitted == case[2][budget + 1], ("%s at %d cells: %s"):format(case[1], budget, result.str))
        assert(vim.fn.strdisplaywidth(fitted) <= budget, result.str)
      end
    end
    for _, key in ipairs(jobs) do
      ui.notify("", nil, { key = key, done = true, clear_after_ms = 0 })
    end
    vim.o.columns = 100
    local short_path = eval(mini.active())
    assert(segment(short_path, "Filename") == "a.cpp", short_path.str)
    assert(segment(short_path, "Git") and segment(short_path, "Git"):find("...", 1, true), short_path.str)
    assert(segment(short_path, "Diagnostics") == "Diag E1 W2", short_path.str)
    assert(segment(short_path, "Lsp") == "LSP +", short_path.str)
    rename(path)
    vim.o.columns = 268

    vim.b.azalea_welcome = true
    local welcome = eval(mini.active())
    assert(segment(welcome, "Filename") == "Ready" and not segment(welcome, "Location"), welcome.str)
    right_group(welcome, "Hint", "i  Edit    :q  Quit")
    assert(mini.active():find("%#AzaleaStatusPanelAlt# %#AzaleaStatusHint#", 1, true))
    vim.b.azalea_welcome = nil
    vim.b.azalea_terminal = true
    local terminal = eval(mini.active())
    assert(segment(terminal, "Filename") == "Shell" and not segment(terminal, "Location"), terminal.str)
    right_group(terminal, "Hint", "Space tt  Hide")
    vim.b.azalea_terminal = nil
    right_group(eval(mini.active()), "Location", "Ln 1, Col 1")

    vim.o.columns = 124
    vim.cmd.vsplit()
    split = api.nvim_get_current_win()
    api.nvim_win_set_width(split, 50)
    local split_width = api.nvim_win_get_width(split)
    assert(split_width == 50 and split_width < vim.o.columns)
    api.nvim_set_current_win(origin)
    vim.g.statusline_winid = split
    local global = eval(mini.active(), vim.o.columns, split)
    assert(segment(global, "Dir") == "src/library/navigation/", global.str)
    assert(segment(global, "ModeNormal") == " Normal ", global.str)
    right_group(global, "Location", "Ln 1, Col 1")
    vim.o.laststatus = 2
    local format = mini.active()
    local local_line = eval(format, split_width, split)
    assert(segment(local_line, "Filename") == name and not segment(local_line, "Dir"), local_line.str)
    assert(segment(local_line, "ModeNormal") == " N " and not segment(local_line, "Git"), local_line.str)
    right_group(local_line, "Location", "1:1")
    assert(vim.deep_equal(parts(local_line), parts(eval(format, 500, split))), local_line.str)

    vim.o.laststatus = 3
    vim.g.statusline_winid = nil
    vim.cmd.copen()
    list_windows[1] = api.nvim_get_current_win()
    api.nvim_set_current_win(origin)
    status_label(list_windows[1], "[Quickfix List]")
    vim.fn.setloclist(split, {}, " ", { items = { { bufnr = buf, lnum = 1, text = "fixture" } } })
    api.nvim_set_current_win(split)
    vim.cmd.lopen()
    list_windows[2] = api.nvim_get_current_win()
    api.nvim_set_current_win(origin)
    status_label(list_windows[2], "[Location List]")
  end, debug.traceback)
  config.options.statusline.style = style
  reading.context, mini.section_lsp = context, lsp
  vim.g.statusline_winid = statusline_winid
  for _, key in ipairs(jobs) do
    ui.notify("", nil, { key = key, done = true, clear_after_ms = 0 })
  end
  vim.diagnostic.reset(ns, buf)
  for _, win in ipairs(list_windows) do
    api.nvim_win_close(win, true)
  end
  if split then
    api.nvim_win_close(split, true)
  end
  api.nvim_set_current_win(origin)
  api.nvim_win_set_buf(origin, original_buf)
  for _, b in ipairs(api.nvim_list_bufs()) do
    if not existing[b] and api.nvim_buf_is_valid(b) then
      api.nvim_buf_delete(b, { force = true })
    end
  end
  vim.o.laststatus, vim.o.columns = laststatus, columns
  vim.fn.winrestview(view)
  for b in pairs(existing) do
    assert(api.nvim_buf_is_valid(b), "fixture removed existing buffer " .. b)
  end
  for _, b in ipairs(api.nvim_list_bufs()) do
    assert(existing[b], "fixture leaked buffer " .. b)
  end
  assert(ok, err)
end
statusline_layout()

local function welcome_layout()
  local layout = require("azalea.ui.welcome").layout
  local display_width = vim.fn.strdisplaywidth
  local sizes = {
    { 35, 12, "hidden" },
    { 36, 11, "hidden" },
    { 36, 12, "compact" },
    { 40, 18, "compact" },
    { 55, 19, "compact" },
    { 56, 18, "compact" },
    { 56, 19, "standard" },
    { 80, 24, "standard" },
    { 105, 30, "standard" },
    { 106, 29, "standard" },
    { 106, 30, "large" },
    { 120, 32, "large" },
    { 268, 57, "large" },
  }
  local dimensions = {
    compact = { 34, 7, 6 },
    standard = { 52, 14, 12 },
    large = { 98, 22, 20 },
  }
  local function check(size, version, ascii, opts)
    local width, height, mode = unpack(size)
    local label = ("%dx%d %s (%s, forced ASCII %s)"):format(width, height, mode, vim.o.ambiwidth, tostring(ascii))
    local lines = layout(width, height, version, opts)
    if mode == "hidden" then
      assert(lines == nil, label)
      return
    end

    assert(lines and #lines == height - 1, label .. " must reserve one real buffer line")
    local compact, large = mode == "compact", mode == "large"
    local block_width, content_height, nonempty_rows = unpack(dimensions[mode])
    local left = math.floor((width - block_width) / 2)
    local top = math.floor((height - 1 - content_height) / 2)
    local right, bottom = width - left - block_width, #lines - top - content_height
    assert(left >= 0 and right >= 0 and math.abs(left - right) <= 1, label .. " horizontal centering")
    assert(top >= 0 and bottom >= 0 and math.abs(top - bottom) <= 1, label .. " vertical centering")

    local groups, drawn, unicode = {}, {}, false
    for i, row in ipairs(lines) do
      local col = 0
      for _, chunk in ipairs(row) do
        local value, group = unpack(chunk)
        for _, code in ipairs(vim.fn.str2list(value)) do
          if ascii then
            assert(code >= 0x20 and code <= 0x7E, label .. " requires printable ASCII")
          else
            assert(code >= 0x20 and not (code >= 0x7F and code <= 0x9F) and not private_use(code), label)
            unicode = unicode or code > 0x7E
          end
        end
        local cells = display_width(value)
        if group then
          local suffix = assert(group:match("^AzaleaWelcome(.+)$"), group)
          groups[suffix] = groups[suffix] or {}
          table.insert(groups[suffix], { row = i - top, col = col - left, width = cells, text = value })
        end
        col = col + cells
      end
      if #row > 0 then
        assert(row[1][1] == string.rep(" ", left) and col == left + block_width and col <= width, label)
        drawn[#drawn + 1] = i
      end
    end
    assert(ascii or unicode, label .. " did not draw Unicode art")
    assert(drawn[1] == top + 1 and drawn[#drawn] == #lines - bottom, label .. " vertical padding")
    assert(#drawn == nonempty_rows, label .. " nonempty rows")

    local function count(group, expected)
      local chunks = groups[group] or {}
      assert(#chunks == expected, ("%s %s expected %d chunks, got %d"):format(label, group, expected, #chunks))
      return chunks
    end
    local function at(chunk, row, col, text, cells)
      assert(chunk and chunk.row == row and chunk.col == col, label .. " wrong placement: " .. vim.inspect(chunk))
      assert(not text or chunk.text == text, label .. " wrong text: " .. chunk.text)
      assert(not cells or chunk.width == cells, label .. " wrong width: " .. chunk.text)
    end
    local logo = count("Logo", large and 5 or (compact and 0 or 3))
    count("Rule", compact and 1 or 0)
    local title_chunk = count("Title", 1)[1]
    local version_chunk = count("Version", 1)[1]
    local version_text = ("Neovim %d.%d.%d"):format(version.major, version.minor, version.patch)
    if not compact then
      local tree_width, center_width = 14, 29
      local title_row, horizon_row = 8, 10
      local bounds = {
        TreeLeaf = { 1, 5, 0, 14 },
        TreeTrunk = { 3, 10, 0, 14 },
        WellRim = { 6, 9, 43, 52 },
        WellWall = { 8, 10, 43, 52 },
        Petal = { 2, 9, 0, 52 },
      }
      if large then
        tree_width, center_width = 26, 54
        title_row, horizon_row = 13, 18
        bounds = {
          TreeLeaf = { 2, 12, 0, 26 },
          TreeTrunk = { 5, 18, 0, 26 },
          WellRim = { 9, 16, 80, 98 },
          WellWall = { 15, 18, 80, 98 },
          Petal = { 2, 16, 0, 98 },
        }
      end
      for i, chunk in ipairs(logo) do
        at(chunk, i + (large and 5 or 3), tree_width + 3, nil, large and 47 or 23)
      end
      for group, range in pairs(bounds) do
        local chunks = groups[group]
        assert(chunks and #chunks > 1, label .. " missing " .. group)
        for _, chunk in ipairs(chunks) do
          assert(chunk.row >= range[1] and chunk.row <= range[2], label .. " " .. group .. " row")
          assert(chunk.col >= range[3] and chunk.col + chunk.width <= range[4], label .. " " .. group .. " column")
        end
      end
      if large then
        local center_petals = {}
        for _, chunk in ipairs(groups.Petal) do
          if chunk.col >= 26 and chunk.col < 80 then
            center_petals[#center_petals + 1] = chunk
          end
        end
        local flower, star, blossom, dot = "❀", "✦", "✿", "·"
        if ascii then
          flower, star, blossom, dot = "*", "*", "*", "."
        end
        local expected = {
          { 2, 2, flower },
          { 2, 22, dot },
          { 3, 10, star },
          { 3, 37, blossom },
          { 4, 45, dot },
          { 8, 53, dot },
          { 15, 42, flower },
          { 16, 49, dot },
        }
        assert(#center_petals == #expected, label .. " center petal count")
        for i, petal in ipairs(expected) do
          at(center_petals[i], petal[1], 26 + petal[2], petal[3], 1)
        end
      end
      local horizon
      for _, chunk in ipairs(groups.Horizon or {}) do
        assert(chunk.row == horizon_row, label .. " horizon row")
        if chunk.col == tree_width then
          horizon = chunk
        end
      end
      at(horizon, horizon_row, tree_width, string.rep(ascii and "-" or "─", center_width), center_width)
      assert(#lines[top + horizon_row + 1] == 0 and #lines[top + horizon_row + 2] == 0, label .. " breathing rows")
      local subtitle = (ascii and " - " or " · ") .. version_text:sub(1, large and 40 or 15)
      local col = tree_width + math.floor((center_width - 11 - display_width(subtitle)) / 2)
      at(title_chunk, title_row, col, "Azalea.nvim", 11)
      at(version_chunk, title_row, col + 11, subtitle)
      assert(version_chunk.col + version_chunk.width <= tree_width + center_width, label .. " version overlapped well")
    else
      at(count("Petal", 1)[1], 1, 0, ascii and "*" or "✿", 1)
      at(title_chunk, 1, 2, "Azalea.nvim", 11)
      local subtitle = version_text:sub(1, 20)
      at(version_chunk, 1, 34 - #subtitle, subtitle)
      assert(version_chunk.col >= 14 and version_chunk.col + version_chunk.width == 34, label .. " compact version")
      at(groups.Rule[1], 2, 0, string.rep(ascii and "-" or "─", 34), 34)
      for _, group in ipairs({ "TreeLeaf", "TreeTrunk", "WellRim", "WellWall", "Horizon" }) do
        count(group, 0)
      end
    end
    local keys, actions = count("Key", 4), count("Action", 4)
    for i, shortcut in ipairs({
      { "Space ff", "Find files" },
      compact and { "Space fg", "Search text" } or { "Space e", "Project tree" },
      compact and { "Space e", "Project tree" } or { "Space fg", "Search text" },
      { "Space ?", "Show shortcuts" },
    }) do
      local row, key_col, action_offset = i + 3, 0, 15
      if large then
        row, key_col, action_offset = i <= 2 and 21 or 22, i % 2 == 1 and 21 or 52, 11
      elseif not compact then
        row, key_col, action_offset = i <= 2 and 13 or 14, i % 2 == 1 and 2 or 26, 10
      end
      at(keys[i], row, key_col, shortcut[1])
      at(actions[i], row, key_col + action_offset, shortcut[2])
    end
  end

  local current_version = { major = 0, minor = 13, patch = 0 }
  local extreme_version = { major = 1234567890123456, minor = 1234567890123456, patch = 1234567890123456 }
  for _, mode in ipairs({
    { ambiwidth = "single", ascii = false },
    { ambiwidth = "single", ascii = true, opts = { ascii = true } },
    { ambiwidth = "double", ascii = true },
  }) do
    with_ambiwidth(mode.ambiwidth, function()
      for _, size in ipairs(sizes) do
        check(size, current_version, mode.ascii, mode.opts)
      end
      for _, size in ipairs({ { 36, 12, "compact" }, { 56, 19, "standard" }, { 106, 30, "large" } }) do
        check(size, { major = 12345, minor = 12345, patch = 12345 }, mode.ascii, mode.opts)
      end
      check({ 106, 30, "large" }, extreme_version, mode.ascii, mode.opts)
    end)
  end
  with_ambiwidth("single", function()
    local previous = vim.fn.getcellwidths()
    local glyph = vim.fn.char2nr("⣐")
    vim.fn.setcellwidths({ { glyph, glyph, 2 } })
    local ok, err = pcall(function()
      check({ 56, 19, "standard" }, current_version, false)
      check({ 106, 30, "large" }, current_version, true)
    end)
    vim.fn.setcellwidths(previous)
    assert(ok, err)
  end)
end
welcome_layout()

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
local glyph_messages = launch("ui", "glyph-statusline", { profile = 'return { icon_style = "glyph" }' })
assert(glyph_messages == "", glyph_messages)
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
