local M = {}
local api, fn = vim.api, vim.fn
local line = require("mini.statusline")
local config = require("azalea.config")
local ui = require("azalea.ui")
local stages = { ["0"] = "Index", ["1"] = "Base", ["2"] = "Ours", ["3"] = "Theirs" }
local mode_groups = {
  MiniStatuslineModeNormal = "ModeNormal",
  MiniStatuslineModeInsert = "ModeInsert",
  MiniStatuslineModeVisual = "ModeVisual",
  MiniStatuslineModeReplace = "ModeReplace",
  MiniStatuslineModeCommand = "ModeCommand",
  MiniStatuslineModeOther = "ModeOther",
}
local shapes = {
  powerline = { left = "\u{e0b0}", right = "\u{e0b2}" },
  slant = { left = "\u{e0bc}", right = "\u{e0ba}" },
  bubbles = { left = "\u{e0b6}", right = "\u{e0b4}" },
}
local left_slots = { "mode", "git", "file" }
local right_slots = { "progress", "diagnostics", "lsp", "right" }
local right_separators = {
  Base = { DiagBg = "SepPanelDiag" },
  DiagBg = { Base = "SepDiagPanel" },
  PanelAlt = { Base = "SepAltPanel", DiagBg = "SepAltDiag" },
}
local caps = { Base = "CapPanel", PanelAlt = "CapAlt", DiagBg = "CapDiag" }
local file_icon_limit = 512
local file_icon_cache, file_icon_pending = {}, {}
local file_icon_cache_size, file_icon_pending_size = 0, 0

local display_width = fn.strdisplaywidth

local function single_line(text)
  return (text:gsub("%c", " "))
end

local function add(parts, group, text)
  if text ~= "" then
    parts[#parts + 1] = "%#AzaleaStatus" .. group .. "#" .. text:gsub("%%", "%%%%")
  end
end

local function render_window()
  local winid = vim.g.statusline_winid
  winid = winid and winid ~= 0 and winid or api.nvim_get_current_win()
  local width = vim.o.laststatus == 3 and vim.o.columns or api.nvim_win_get_width(winid)
  return winid, api.nvim_win_get_buf(winid), width
end

local function evaluate(winid, format)
  return api.nvim_eval_statusline(format, { winid = winid, maxwidth = 1000 }).str
end

local function basename(path)
  return path:match("([^/]+)/?$") or path
end

local function label(winid, buf, width)
  local ft, bt = vim.bo[buf].filetype, vim.bo[buf].buftype
  local vars, path = vim.b[buf], api.nvim_buf_get_name(buf)
  local file = { dir = "", flags = {}, flags_width = 0, terminal = bt == "terminal" }
  local function flag(group, value)
    if value ~= "" then
      file.flags[#file.flags + 1] = { group = group, text = value }
      file.flags_width = file.flags_width + display_width(value)
    end
  end

  if vars.azalea_welcome then
    file.name, file.hint = "Ready", "i  Edit    :q  Quit"
  elseif ft == "fugitive" then
    file.name = "Git status"
  elseif vim.startswith(path, "fugitive://") then
    file.name = (stages[path:match("//([0-3])/")] or "Git") .. "  " .. fn.strtrans(basename(path))
    flag("Modified", evaluate(winid, "%m"))
    flag("Readonly", evaluate(winid, "%r"))
  elseif ft == "oil" then
    file.name = "Files  " .. fn.strtrans(path:match("([^/]+)/?$") or "/")
    flag("Modified", evaluate(winid, "%m"))
  elseif ft == "aerial" then
    file.name = "Outline"
  elseif vars.azalea_terminal then
    file.name = "Shell"
    file.hint = fn.mode() == "t" and [[Ctrl-\ Ctrl-N  Normal]] or "Space tt  Hide"
  else
    file.regular = bt == "" and path ~= ""
    if path == "" then
      local native = bt ~= "" and fn.strtrans(evaluate(winid, "%t")) or ""
      file.name = native ~= "" and native or "[No Name]"
    else
      file.name = fn.strtrans(basename(path))
      if width >= 65 and bt ~= "terminal" then
        -- Oil can leave %f absolute after renaming below a window-local cwd.
        local prefix = fn.getcwd(winid):gsub("/$", "") .. "/"
        local relative = path:match("^" .. vim.pesc(prefix) .. "(.*)$") or evaluate(winid, "%f")
        file.dir = fn.strtrans(relative:match("^(.*/)[^/]+/?$") or "")
      end
    end
    flag("Modified", evaluate(winid, "%m"))
    flag("Readonly", evaluate(winid, "%r"))
    if bt == "" and vars.azalea_largefile then
      flag("Large", " [Large]")
    end
  end
  return file
end

-- Keep composing characters attached to their base character while fitting
-- either end of a segment to its display width.
local function fit_edge(value, budget, from_end)
  if budget <= 0 then
    return ""
  end
  local count = fn.strcharlen(value)
  local low, high, fitted = 1, count, ""
  while low <= high do
    local length = math.floor((low + high) / 2)
    local part = fn.strcharpart(value, from_end and count - length or 0, length, true)
    if display_width(part) <= budget then
      fitted, low = part, length + 1
    else
      high = length - 1
    end
  end
  return fitted
end

local function middle(value, budget)
  if display_width(value) <= budget then
    return value
  end
  if budget <= 3 then
    return fit_edge(value, budget, true)
  end
  local head = fit_edge(value, math.floor((budget - 3) * 0.55))
  local tail = fit_edge(value, budget - 3 - display_width(head), true)
  return head .. "..." .. tail
end

local function fit_directory(dir, budget)
  if display_width(dir) <= budget then
    return dir
  end
  if budget < 4 then
    return ""
  end
  for slash in dir:gmatch("()/") do
    local tail = ".../" .. dir:match(".*", slash + 1)
    if display_width(tail) <= budget then
      return tail
    end
  end
  return ""
end

local function fit_file(file, budget)
  local name_budget = math.max(0, budget - file.flags_width)
  local name = middle(file.name, name_budget)
  local width = display_width(name)
  local dir = fit_directory(file.dir, name_budget - width)
  local segments = { { group = "Dir", text = dir }, { group = "Filename", text = name } }
  width = width + display_width(dir)
  for _, flag in ipairs(file.flags) do
    local flag_width = display_width(flag.text)
    if width + flag_width <= budget then
      segments[#segments + 1] = flag
      width = width + flag_width
    end
  end
  return segments, width
end

local function extra_width(text)
  return text == "" and 0 or display_width(text) + 2
end

local function fit_progress(progress, budget)
  if display_width(progress) <= budget then
    return progress
  end
  if budget <= 0 then
    return ""
  end
  local ellipsis = ">"
  -- Devon includes the concurrent job count as a suffix.
  local message, suffix = progress:match("^(.*)( %(%+%d+%))$")
  if suffix then
    local suffix_width = display_width(suffix)
    if budget >= suffix_width + 2 then
      local head = fit_edge(message, budget - 1 - suffix_width)
      if head ~= "" then
        return head .. ellipsis .. suffix
      end
    end
  end
  message = message or progress
  if budget == 1 then
    return fit_edge(message, budget)
  end
  local head = fit_edge(message, budget - 1)
  return head ~= "" and head .. ellipsis or fit_edge(message, budget)
end

local function segment_zone(surface, group, value)
  return { surface = surface, segments = { { group = group, text = value } } }
end

local function left_separator(previous, surface)
  if previous == "PanelAlt" then
    return "SepAltPanel"
  elseif previous and previous ~= "Base" then
    return "Sep" .. previous .. (surface == "PanelAlt" and "Alt" or "Panel")
  end
end

local function geometry_width(layout, style)
  if style == "blocks" then
    return 0
  end
  local width, previous = 0, nil
  for _, slot in ipairs(left_slots) do
    local zone = layout[slot]
    if zone then
      if style == "bubbles" then
        width = width + (previous and 3 or 2)
      elseif left_separator(previous, zone.surface) then
        width = width + 1
      end
      previous = zone.surface
    end
  end
  previous = "Base"
  for _, slot in ipairs(right_slots) do
    local zone = layout[slot]
    if zone then
      if style == "bubbles" then
        width = width + 3
      elseif right_separators[zone.surface][previous] then
        width = width + 1
      end
      previous = zone.surface
    end
  end
  return width
end

local function draw_layout(layout, style)
  local parts, previous = {}, nil
  local shape = shapes[style]
  local fill = style == "bubbles" and "Canvas" or "Base"
  local function draw(slots, right)
    for _, slot in ipairs(slots) do
      local zone = layout[slot]
      if zone then
        local surface = zone.surface
        if style == "bubbles" then
          if previous then
            add(parts, "Canvas", " ")
          end
          add(parts, caps[surface] or "Cap" .. surface, shape.left)
        elseif shape then
          local separator = right and right_separators[surface][previous]
            or not right and left_separator(previous, surface)
          if separator then
            add(parts, separator, right and shape.right or shape.left)
          end
        end
        if slot == "mode" then
          add(parts, surface, " " .. zone.segments[1].text .. " ")
        else
          add(parts, surface, " ")
          for _, segment in ipairs(zone.segments) do
            add(parts, segment.group, segment.text)
          end
          add(parts, surface, " ")
        end
        if style == "bubbles" then
          add(parts, caps[surface] or "Cap" .. surface, shape.right)
        end
        previous = surface
      end
    end
  end
  draw(left_slots, false)
  parts[#parts + 1] = "%#AzaleaStatus" .. fill .. "#%="
  previous = "Base"
  draw(right_slots, true)
  return table.concat(parts)
end

local function fit_text(value, budget)
  return display_width(value) <= budget and value or ""
end

local function file_icon(icons, name)
  local style = icons.config and icons.config.style or "glyph"
  local key = style .. "\0" .. name
  local cached = file_icon_cache[key]
  if cached ~= nil then
    return cached or nil
  end
  if file_icon_pending[key] or file_icon_pending_size >= file_icon_limit then
    return
  end

  file_icon_pending[key] = true
  file_icon_pending_size = file_icon_pending_size + 1
  -- A cold filename lookup can run filetype detection, including filesystem probes.
  vim.schedule(function()
    file_icon_pending[key] = nil
    file_icon_pending_size = file_icon_pending_size - 1
    if style ~= (icons.config and icons.config.style or "glyph") then
      return
    end
    local ok, icon = pcall(icons.get, "file", name)
    local resolved = ok and type(icon) == "string" and icon ~= "" and icon or false
    if file_icon_cache_size >= file_icon_limit then
      file_icon_cache, file_icon_cache_size = {}, 0
    end
    file_icon_cache[key] = resolved
    file_icon_cache_size = file_icon_cache_size + 1
    if resolved then
      pcall(vim.cmd.redrawstatus)
    end
  end)
end

local function render_active(winid, buf, width)
  if width < 2 then
    return "%#AzaleaStatusBase#%="
  end

  local glyphs = config.options.icon_style == "glyph"
  local style = glyphs and (config.options.statusline and config.options.statusline.style or "powerline") or "blocks"
  local shape = shapes[style]
  if width < 65 or not shape or display_width(shape.left) ~= 1 or display_width(shape.right) ~= 1 then
    style = "blocks"
  end

  local file = label(winid, buf, width)
  local mode, mode_group = line.section_mode({ trunc_width = 76 })
  local right_group = file.hint and "Hint" or "Location"
  local right = file.hint or evaluate(winid, width < 90 and "%l:%v" or "Ln %l, Col %v")
  local progress_cap = math.min(48, math.floor(width * 0.30))
  local progress = single_line((ui.status_segment(math.max(14, progress_cap)):gsub("%%%%", "%%")))
  local core = display_width(file.name) + file.flags_width
  local reserved = progress ~= "" and math.min(14, display_width(progress)) + 2 or 0

  -- Every zone has two padding cells, including the file zone.
  local function space()
    return math.max(0, width - 2 - extra_width(mode) - extra_width(right))
  end

  if core + reserved > space() and not file.hint and width >= 90 then
    right = evaluate(winid, "%l:%v")
  end
  if core + reserved > space() and width >= 76 then
    mode = line.section_mode({ trunc_width = math.huge })
  end
  if core + reserved > space() then
    reserved = math.max(0, math.min(reserved, space() - core))
    if reserved <= 2 then
      reserved = 0
    end
  end

  -- At very small widths, leave room for at least part of the label.
  local label_floor = math.min(core, file.flags_width + 1)
  if space() < label_floor then
    local right_budget = math.max(0, width - 2 - extra_width(mode) - label_floor - 2)
    right = file.hint and fit_edge(right, right_budget) or ""
    if space() < label_floor then
      mode = ""
    end
  end

  local available = space()
  local file_budget = available - reserved
  if file.regular and width >= 65 then
    local path_cap = math.max(display_width(file.name), math.floor(width * 0.45))
    file_budget = math.min(file_budget, path_cap + file.flags_width)
  end
  local file_parts, file_width = fit_file(file, file_budget)
  local remaining = available - file_width
  local layout = { file = { surface = "Base", segments = file_parts } }
  if mode ~= "" then
    local group = mode_groups[mode_group] or "ModeOther"
    layout.mode = segment_zone(group, group, single_line(mode))
  end
  if right ~= "" then
    layout.right = segment_zone("PanelAlt", right_group, right)
  end
  if reserved > 0 then
    layout.progress = segment_zone("Base", "Progress", progress)
  end
  local geometry = geometry_width(layout, style)
  if geometry > remaining - reserved then
    style, geometry = "blocks", 0
  end
  remaining = remaining - geometry

  local function admit(slot, surface, group, value, fit, protect)
    local previous = layout[slot]
    local zone = segment_zone(surface, group, value)
    layout[slot] = zone
    local cost = geometry_width(layout, style)
    local adjusted = remaining - (cost - geometry)
    local text = fit(single_line(value), adjusted - protect - 2)
    if text == "" then
      layout[slot] = nil
      if previous then
        local without = geometry_width(layout, style)
        remaining = remaining + geometry - without
        geometry = without
      end
    else
      zone.segments[1].text = text
      remaining = adjusted - extra_width(text)
      geometry = cost
    end
  end

  -- Protect the minimum progress reservation before considering diagnostics.
  if width >= 60 then
    local value = line.section_diagnostics({ trunc_width = 60, icon = (not glyphs or width < 65) and "Diag" or nil })
    admit("diagnostics", "DiagBg", "Diagnostics", value, fit_text, reserved)
  end
  admit("progress", "Base", "Progress", progress, function(value, budget)
    return fit_progress(value, math.max(0, reserved - 2, math.min(progress_cap, budget)))
  end, 0)
  if width >= 75 then
    local value = line.section_lsp({ trunc_width = 75, icon = not glyphs and "LSP" or nil })
    admit("lsp", "Base", "Lsp", value, fit_text, 0)
  end

  if width >= 100 and not file.hint and not file.terminal then
    local value = line.section_git({ trunc_width = 100, icon = not glyphs and "Git" or nil })
    admit("git", "PanelAlt", "Git", value, function(branch, budget)
      local cap = math.min(60, math.floor(width * 0.22), budget)
      return cap >= 14 and middle(branch, cap) or fit_text(branch, cap)
    end, 0)
  end

  if glyphs and width >= 65 and file.regular and remaining >= 2 then
    local ok, icons = pcall(require, "mini.icons")
    if ok then
      local ft = vim.bo[buf].filetype
      local icon
      if ft == "" then
        icon = file_icon(icons, file.name)
      else
        icon = icons.get("filetype", ft)
      end
      if icon and icon ~= "" and display_width(icon) + 1 <= remaining then
        table.insert(file_parts, 1, { group = "FileIcon", text = icon .. " " })
        remaining = remaining - display_width(icon) - 1
      end
    end
  end

  local context_budget = math.min(56, remaining - 3)
  if width >= 80 and file.regular and context_budget >= 4 then
    local context = single_line(require("azalea.reading").context(context_budget))
    if context ~= "" and display_width(context) <= context_budget then
      file_parts[#file_parts + 1] = { group = "Separator", text = " | " }
      file_parts[#file_parts + 1] = { group = "Context", text = context }
    end
  end

  return draw_layout(layout, style)
end

local function active()
  local winid, buf, width = render_window()
  -- Mini's sections and the reading context use the current window.
  if winid ~= api.nvim_get_current_win() then
    return api.nvim_win_call(winid, function()
      return render_active(winid, buf, width)
    end)
  end
  return render_active(winid, buf, width)
end

local function inactive()
  local winid, buf, width = render_window()
  local parts = { "%#AzaleaStatusInactive#" }
  if width >= 2 then
    parts[#parts + 1] = " "
    local segments = fit_file(label(winid, buf, width), width - 2)
    for _, segment in ipairs(segments) do
      add(parts, "Inactive", segment.text)
    end
    parts[#parts + 1] = " "
  end
  parts[#parts + 1] = "%="
  return table.concat(parts)
end

function M.setup()
  ui.statusline_active = active
  line.setup({
    content = { active = active, inactive = inactive },
    use_icons = config.options.icon_style == "glyph",
  })
  require("azalea.ui.highlights").setup()
  vim.o.showmode = false
end

return M
