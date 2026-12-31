local M = {}
local api = vim.api
local sources = {
  "Normal",
  "StatusLine",
  "StatusLineNC",
  "CursorLine",
  "NormalFloat",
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
}

local function linear(channel)
  local s = channel / 255
  return s <= 0.04045 and s / 12.92 or ((s + 0.055) / 1.055) ^ 2.4
end

local function rgb(r, g, b, index)
  return { r = r, g = g, b = b, luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b), index = index }
end

local function unpack_rgb(value, index)
  return rgb(math.floor(value / 65536), math.floor(value / 256) % 256, value % 256, index)
end

local function pack(color)
  return color.r * 65536 + color.g * 256 + color.b
end

local black, white = rgb(0, 0, 0), rgb(255, 255, 255)
local xterm = {}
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
for i, value in ipairs(ansi) do
  xterm[i - 1] = unpack_rgb(value, i - 1)
end
local levels = { 0, 95, 135, 175, 215, 255 }
for i = 16, 231 do
  local offset = i - 16
  xterm[i] = rgb(levels[math.floor(offset / 36) + 1], levels[math.floor(offset / 6) % 6 + 1], levels[offset % 6 + 1], i)
end
for i = 232, 255 do
  local level = 8 + 10 * (i - 232)
  xterm[i] = rgb(level, level, level, i)
end

local function contrast(a, b)
  return (math.max(a.luminance, b.luminance) + 0.05) / (math.min(a.luminance, b.luminance) + 0.05)
end

local function mix(a, b, t)
  return rgb(
    math.floor(a.r * (1 - t) + b.r * t + 0.5),
    math.floor(a.g * (1 - t) + b.g * t + 0.5),
    math.floor(a.b * (1 - t) + b.b * t + 0.5)
  )
end

local function contrasting(surface)
  return contrast(black, surface) > contrast(white, surface) and black or white
end

local function distance_squared(a, b)
  return (a.r - b.r) ^ 2 + (a.g - b.g) ^ 2 + (a.b - b.b) ^ 2
end

local function chroma(color)
  return math.max(color.r, color.g, color.b) - math.min(color.r, color.g, color.b)
end

local function hue_aligned(a, b)
  local ar, ag, ab = a.r - a.g, a.g - a.b, a.b - a.r
  local br, bg, bb = b.r - b.g, b.g - b.b, b.b - b.r
  local dot = ar * br + ag * bg + ab * bb
  return dot > 0 and dot >= 0.70 * math.sqrt((ar * ar + ag * ag + ab * ab) * (br * br + bg * bg + bb * bb))
end

local function palette_candidates(terminal, target, endpoints)
  local candidates = {}
  if terminal then
    for i = 16, 255 do
      candidates[#candidates + 1] = xterm[i]
    end
  else
    candidates[1] = target
    for _, endpoint in ipairs(endpoints) do
      for step = 1, 20 do
        candidates[#candidates + 1] = mix(target, endpoint, step / 20)
      end
    end
  end
  return candidates
end

-- Explicit ANSI indices are retained when readable. Synthesized colors
-- use only the fixed palette so they are less dependent on terminal settings.
local function quantize(color, surface, minimum)
  if color.index and (not surface or contrast(color, surface) >= minimum) then
    return color
  end
  local nearest, distance = nil, math.huge
  for i = 16, 255 do
    local entry = xterm[i]
    if not surface or contrast(entry, surface) >= minimum then
      local d = distance_squared(entry, color)
      if d < distance then
        nearest, distance = entry, d
      end
    end
  end
  return nearest
end

local function readable(candidate, surface, ink, minimum, terminal)
  local function fit(color)
    if contrast(color, surface) >= minimum then
      if terminal then
        return quantize(color, surface, minimum)
      end
      return color
    end
  end

  candidate = candidate or ink
  local color = fit(candidate)
  if color then
    return color
  end
  for _, target in ipairs({ ink, contrasting(surface) }) do
    for step = 1, 10 do
      color = fit(mix(candidate, target, step / 10))
      if color then
        return color
      end
    end
  end
end

local function chromatic_ink(source, surface, ink, terminal)
  if source and chroma(source) >= 16 then
    if contrast(source, surface) >= 4.5 and (not terminal or source.index) then
      return source
    end
    local best, score = nil, math.huge
    for _, candidate in ipairs(palette_candidates(terminal, source, { black, white })) do
      if chroma(candidate) >= 8 and hue_aligned(source, candidate) and contrast(candidate, surface) >= 4.5 then
        local distance = distance_squared(candidate, source)
        if distance < score then
          best, score = candidate, distance
        end
      end
    end
    if best then
      return best
    end
  end
  return readable(source, surface, ink, 4.5, terminal)
end

local function pair_key(fg, bg)
  return pack(fg) * 0x1000000 + pack(bg)
end

local function mode_surfaces(candidates, panel, panel_alt, canvas_value)
  local backgrounds = {}
  local tint_limit = math.max(64, chroma(panel) + 40)
  local alt_value = pack(panel_alt)
  for _, bg in ipairs(candidates) do
    local separation = contrast(bg, panel)
    local value = pack(bg)
    if separation >= 1.06 and value ~= alt_value and value ~= canvas_value then
      local saturation = chroma(bg)
      backgrounds[#backgrounds + 1] = {
        color = bg,
        saturation = saturation,
        restrained = separation <= 2.0 and saturation <= tint_limit,
      }
    end
  end
  return backgrounds
end

local function mode_pair(source, target, panel, primary, terminal, surfaces, used_fg, used_pair)
  local candidates = palette_candidates(terminal, source, { contrasting(panel) })
  if terminal and source.index and source.index < 16 then
    table.insert(candidates, 1, source)
  end

  local foregrounds, backgrounds = {}, {}
  local lighter = primary.luminance > panel.luminance
  local source_chroma = chroma(source)
  for _, fg in ipairs(candidates) do
    if fg.luminance ~= panel.luminance and (fg.luminance > panel.luminance) == lighter then
      foregrounds[#foregrounds + 1] = {
        color = fg,
        score = 3 * distance_squared(fg, source) + (used_fg[pack(fg)] and 6400 or 0),
        aligned = source_chroma < 16 or (chroma(fg) >= math.min(32, 0.35 * source_chroma) and hue_aligned(source, fg)),
      }
    end
  end

  for _, surface in ipairs(surfaces) do
    local bg = surface.color
    local penalty = surface.saturation < 16 and 3200 or (hue_aligned(source, bg) and 0 or 7500)
    backgrounds[#backgrounds + 1] = {
      color = bg,
      score = distance_squared(bg, target) + penalty,
      restrained = surface.restrained,
    }
  end

  local function select_pair(relax_tint, relax_hue)
    local best_fg, best_bg, best_score = nil, nil, math.huge
    for _, fg in ipairs(foregrounds) do
      if fg.aligned or relax_hue then
        for _, bg in ipairs(backgrounds) do
          local score = fg.score + bg.score
          if
            score < best_score
            and (bg.restrained or relax_tint)
            and contrast(fg.color, bg.color) >= 4.5
            and (fg.color.luminance > bg.color.luminance) == lighter
            and not used_pair[pair_key(fg.color, bg.color)]
          then
            best_fg, best_bg, best_score = fg.color, bg.color, score
          end
        end
      end
    end
    return best_fg, best_bg
  end

  for stage = 1, 3 do
    local fg, bg = select_pair(stage >= 2, stage == 3)
    if fg then
      return fg, bg
    end
  end

  for _, candidate in ipairs(backgrounds) do
    local bg = candidate.color
    local fg = readable(source, bg, primary, 4.5, terminal)
    if not used_pair[pair_key(fg, bg)] then
      return fg, bg
    end
  end
end

local function source_colors(hl, normal, terminal)
  local fg, bg, reverse
  if terminal then
    fg, bg, reverse = xterm[hl.ctermfg], xterm[hl.ctermbg], hl.cterm and hl.cterm.reverse
  else
    fg, bg, reverse = hl.fg and unpack_rgb(hl.fg), hl.bg and unpack_rgb(hl.bg), hl.reverse
  end
  -- Some themes only set the cterm reverse bit and provide a complete RGB
  -- pair. Use that pair instead of reversing the terminal's default colors.
  local has_other_colors = terminal and (hl.fg or hl.bg) or not terminal and (hl.ctermfg or hl.ctermbg)
  if reverse and (fg or bg or not has_other_colors) then
    return bg or normal.bg, fg or normal.fg
  end
  return fg, bg
end

local function palette(highlights, terminal)
  local function convert(color)
    return color and (terminal and quantize(color) or color)
  end

  local normal_fg, normal_bg = source_colors(highlights.Normal, {}, terminal)
  local other_fg, other_bg = source_colors(highlights.Normal, {}, not terminal)
  local canvas = convert(normal_bg or other_bg) or (vim.o.background == "light" and white or black)
  local ink = convert(normal_fg or other_fg) or contrasting(canvas)
  if terminal then
    canvas, ink = quantize(canvas), quantize(ink)
  end
  local normal, other_normal = { fg = ink, bg = canvas }, { fg = other_fg or ink, bg = other_bg or canvas }

  local colors = {}
  for _, name in ipairs(sources) do
    if name ~= "Normal" then
      local fg, bg = source_colors(highlights[name], normal, terminal)
      local alt_fg, alt_bg = source_colors(highlights[name], other_normal, not terminal)
      colors[name] = { fg = convert(fg or alt_fg), bg = convert(bg or alt_bg), semantic = fg or alt_fg }
    end
  end

  local function surface(candidate)
    return candidate and contrast(candidate, canvas) >= 1.06 and candidate or nil
  end

  local panel = surface(colors.StatusLine.bg) or surface(colors.NormalFloat.bg) or surface(colors.CursorLine.bg)
  if not panel then
    local tint = mix(canvas, contrasting(canvas), 0.10)
    if contrast(ink, canvas) >= 4.5 then
      tint = mix(canvas, ink, 0.10)
    end
    panel = terminal and quantize(tint, canvas, 1.06) or surface(tint) or mix(canvas, contrasting(canvas), 0.10)
  end
  local inactive_panel = surface(colors.StatusLineNC.bg) or panel

  local function primary_minimum(bg)
    return contrast(contrasting(bg), bg) >= 7 and 7 or 4.5
  end

  local primary = readable(colors.StatusLine.fg, panel, ink, primary_minimum(panel), terminal)
  local muted = colors.Comment.fg or colors.StatusLineNC.fg or primary
  if contrast(muted, panel) >= contrast(primary, panel) then
    muted = mix(muted, panel, 0.25)
  end
  local secondary = readable(muted, panel, primary, 4.5, terminal)
  local function on_panel(color, minimum)
    return readable(color, panel, primary, minimum or 4.5, terminal)
  end

  local groups = {}
  local function set(name, fg, bg, bold)
    groups[name] = { fg = fg, bg = bg, bold = bold == true }
  end

  local function nearby_surface(target, accept, penalty)
    local best, score = nil, math.huge
    for _, bg in ipairs(palette_candidates(terminal, target, { black, white })) do
      if accept(bg) then
        local distance = distance_squared(bg, target) + (penalty and penalty(bg) or 0)
        if distance < score then
          best, score = bg, distance
        end
      end
    end
    return best
  end

  local panel_value, canvas_value = pack(panel), pack(canvas)
  local function off_panel_and_canvas(bg)
    local value = pack(bg)
    return value ~= panel_value and value ~= canvas_value
  end
  local normal_tint = nearby_surface(mix(panel, primary, 0.16), function(bg)
    return off_panel_and_canvas(bg) and contrast(primary, bg) >= 4.5
  end) or panel
  local normal_value = pack(normal_tint)
  local panel_alt = nearby_surface(mix(panel, primary, 0.08), function(bg)
    local value = pack(bg)
    return value ~= normal_value and value ~= canvas_value and contrast(bg, panel) >= 1.06
  end)
  local alt_value = pack(panel_alt)
  local diagnostic = colors.DiagnosticError.semantic or colors.DiagnosticWarn.semantic or primary
  local diag_bg = nearby_surface(mix(panel, diagnostic, 0.12), function(bg)
    return off_panel_and_canvas(bg) and pack(bg) ~= alt_value and contrast(contrasting(bg), bg) >= 4.5
  end, function(bg)
    return chroma(diagnostic) >= 16 and chroma(bg) < 16 and 400 or 0
  end)

  local function accent(source, bg)
    return chromatic_ink(source, bg, primary, terminal)
  end
  local warn, info = on_panel(colors.DiagnosticWarn.fg), on_panel(colors.DiagnosticInfo.fg)
  local flank_ink = readable(primary, panel_alt, ink, primary_minimum(panel_alt), terminal)
  local diagnostic_ink = accent(diagnostic, diag_bg)
  set("StatusBase", primary, panel)
  set("StatusPanelAlt", flank_ink, panel_alt)
  set("StatusCanvas", readable(ink, canvas, ink, primary_minimum(canvas), terminal), canvas)
  set(
    "StatusGit",
    accent(colors.String.semantic or colors.DiagnosticOk.semantic or colors.Function.semantic, panel_alt),
    panel_alt
  )
  set("StatusDir", secondary, panel)
  set("StatusFileIcon", on_panel(colors.Function.fg or colors.DiagnosticInfo.fg), panel)
  set("StatusFilename", primary, panel, true)
  set("StatusModified", warn, panel, true)
  set("StatusReadonly", warn, panel)
  set("StatusLarge", info, panel)
  set("StatusSeparator", on_panel(mix(secondary, panel, 0.45), 2), panel)
  set("StatusContext", accent(mix(colors.Function.semantic or primary, primary, 0.15), panel), panel)
  set("StatusProgress", info, panel)
  set("StatusDiagBg", diagnostic_ink, diag_bg)
  set("StatusDiagnostics", diagnostic_ink, diag_bg, true)
  set(
    "StatusLsp",
    accent(colors.DiagnosticOk.semantic or colors.String.semantic or colors.DiagnosticInfo.semantic, panel),
    panel
  )
  set("StatusLocation", flank_ink, panel_alt, true)
  set("StatusHint", readable(secondary, panel_alt, flank_ink, 4.5, terminal), panel_alt)
  set(
    "StatusInactive",
    readable(colors.StatusLineNC.fg or muted, inactive_panel, primary, 4.5, terminal),
    inactive_panel
  )

  local function set_mode(name, fg, bg)
    set("StatusMode" .. name, fg, bg, true)
    set("StatusSepMode" .. name .. "Panel", bg, panel)
    set("StatusSepMode" .. name .. "Alt", bg, panel_alt)
    set("StatusCapMode" .. name, bg, canvas)
  end
  set_mode("Normal", primary, normal_tint)
  local used_fg = { [pack(primary)] = true }
  local used_pair = { [pair_key(primary, normal_tint)] = true }
  local terminal_surfaces = terminal and mode_surfaces(palette_candidates(true), panel, panel_alt, canvas_value)
  local function mode(name, source, amount)
    source = source or primary
    local target = mix(panel, source, amount)
    local surfaces = terminal_surfaces
      or mode_surfaces(palette_candidates(false, target, { black, white, panel }), panel, panel_alt, canvas_value)
    local fg, bg = mode_pair(source, target, panel, primary, terminal, surfaces, used_fg, used_pair)
    used_fg[pack(fg)], used_pair[pair_key(fg, bg)] = true, true
    set_mode(name, fg, bg)
  end

  local statement = colors.Statement.semantic
  local visual = statement and chroma(statement) >= 16 and statement
    or colors.DiagnosticHint.semantic
    or colors.Special.semantic
    or statement
  mode("Insert", colors.String.semantic or colors.DiagnosticOk.semantic, 0.18)
  mode("Visual", visual, 0.20)
  mode("Replace", colors.DiagnosticError.semantic, 0.18)
  mode("Command", colors.DiagnosticWarn.semantic or colors.Special.semantic, 0.18)
  mode("Other", colors.DiagnosticInfo.semantic or colors.Function.semantic, 0.16)

  set("StatusSepAltPanel", panel_alt, panel)
  set("StatusSepDiagPanel", diag_bg, panel)
  set("StatusSepPanelDiag", panel, diag_bg)
  set("StatusSepAltDiag", panel_alt, diag_bg)
  set("StatusCapPanel", panel, canvas)
  set("StatusCapAlt", panel_alt, canvas)
  set("StatusCapDiag", diag_bg, canvas)

  local welcome_ink = readable(ink, canvas, ink, primary_minimum(canvas), terminal)
  local welcome_accent = chromatic_ink(colors.Function.semantic or colors.Title.semantic, canvas, welcome_ink, terminal)
  local welcome_muted = readable(colors.Comment.fg, canvas, welcome_ink, 4.5, terminal)
  local landscape = readable(mix(welcome_muted, canvas, 0.45), canvas, welcome_ink, 2, terminal)
  local leaf = colors.String.semantic or colors.DiagnosticOk.semantic or welcome_accent
  local petal = colors.DiagnosticError.semantic
    or colors.ErrorMsg.semantic
    or colors.DiagnosticWarn.semantic
    or welcome_accent
  local rim = colors.Function.semantic or colors.DiagnosticInfo.semantic or welcome_accent
  set("WelcomeLogo", welcome_ink, nil, true)
  set("WelcomeTitle", welcome_ink, nil, true)
  set("WelcomeVersion", welcome_muted)
  set("WelcomeRule", landscape)
  set("WelcomeKey", welcome_accent, nil, true)
  set("WelcomeAction", welcome_ink)
  set("WelcomeTreeLeaf", chromatic_ink(leaf, canvas, welcome_ink, terminal))
  set("WelcomeTreeTrunk", welcome_muted)
  set("WelcomePetal", chromatic_ink(petal, canvas, welcome_ink, terminal))
  set("WelcomeWellRim", chromatic_ink(rim, canvas, welcome_ink, terminal))
  set("WelcomeWellWall", readable(colors.StatusLineNC.fg or colors.Comment.fg, canvas, welcome_muted, 4.5, terminal))
  set("WelcomeHorizon", landscape)

  return groups
end

function M.apply()
  local highlights = {}
  for _, name in ipairs(sources) do
    highlights[name] = api.nvim_get_hl(0, { name = name, link = false, create = false })
  end
  local gui, terminal = palette(highlights, false), palette(highlights, true)
  for name, colors in pairs(gui) do
    local cterm = terminal[name]
    local status = vim.startswith(name, "Status")
    api.nvim_set_hl(0, "Azalea" .. name, {
      fg = pack(colors.fg),
      bg = colors.bg and pack(colors.bg),
      ctermfg = cterm.fg.index,
      ctermbg = cterm.bg and cterm.bg.index,
      bold = colors.bold,
      italic = false,
      reverse = false,
      underline = false,
      undercurl = false,
      standout = false,
      nocombine = status,
      cterm = status and { bold = colors.bold, nocombine = true } or { bold = colors.bold },
    })
  end
end

function M.setup()
  local group = api.nvim_create_augroup("AzaleaUiHighlights", { clear = true })
  api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = function()
      M.apply()
    end,
  })
  api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = { "termguicolors", "background" },
    callback = function()
      M.apply()
    end,
  })
  M.apply()
end

return M
