local M = {}
local api = vim.api
local display_width = vim.fn.strdisplaywidth

-- The tree and well span 14 and 9 cells, respectively, on either side of the 29-cell center.
local tree_rows = {
  { { "    ", "" }, { "⣠⣤⣤⣄", "G" }, { "      ", "" } },
  { { "  ", "" }, { "⠘⢿⣿⣿⣿⣿⣿⣧", "G" }, { "⣤", "R" }, { "⣤⣀⡀", "G" } },
  {
    { " ", "" },
    { "⢀⣠", "G" },
    { "⣤", "R" },
    { "⣀⡀", "G" },
    { "⡆", "T" },
    { "⠈⣙⡿", "G" },
    { "⠿⠻⠿", "R" },
    { "⠁", "G" },
  },
  {
    { "⠐⠾⠿", "G" },
    { "⣿", "R" },
    { "⠿", "G" },
    { "⢿⡴", "T" },
    { "⣯⣥", "G" },
    { "⡄", "R" },
    { "    ", "" },
  },
  { { "   ", "" }, { "⠈⢧⣸", "T" }, { "⢹⠟⠛", "G" }, { "⠛", "R" }, { "⠁", "G" }, { "   ", "" } },
  { { "     ", "" }, { "⡷⠃", "T" }, { "       ", "" } },
  { { "     ", "" }, { "⢱", "T" }, { "        ", "" } },
  { { "    ", "" }, { "⢰⣿", "T" }, { "        ", "" } },
  { { "    ", "" }, { "⣼⡟", "T" }, { "        ", "" } },
  { { "⠒⠒", "H" }, { "⠤⢾⣿⠷⠤", "T" }, { "⠒⠒⠒⠒⠒⠒⠒", "H" } },
}

local well_rows = {
  { { "         ", "" } },
  { { "         ", "" } },
  { { "         ", "" } },
  { { "         ", "" } },
  { { "         ", "" } },
  { { "  ", "" }, { "⠸⣄⣸⡆", "B" }, { " ", "" }, { "⣀", "R" }, { " ", "" } },
  { { "   ", "" }, { "⢧⠤⢵", "B" }, { " ", "" }, { "⠁", "R" }, { " ", "" } },
  { { " ", "" }, { "⣔⣚⠘⠄⠈⣛⣒", "B" }, { "⡄", "W" } },
  {
    { " ", "" },
    { "⣏", "W" },
    { "⣉", "B" },
    { "⣻", "W" },
    { "⣛", "B" },
    { "⣻", "W" },
    { "⣋⣉", "B" },
    { "⡇", "W" },
  },
  { { "⠒", "H" }, { "⠣⠼⠤⠼⠤⠼⠤⠓", "W" } },
}

local ascii_tree_rows = {
  { { "     ", "" }, { "__", "G" }, { "       ", "" } },
  { { "   ", "" }, { "_/", "G" }, { "*", "R" }, { " \\__", "G" }, { "    ", "" } },
  { { "  ", "" }, { "/____", "G" }, { "*", "R" }, { "_ \\__", "G" }, { " ", "" } },
  { { " .-", "G" }, { "*", "R" }, { "-._", "G" }, { " \\", "T" }, { "___/", "G" }, { " ", "" } },
  { { " \\____/", "G" }, { "\\/", "T" }, { " ", "" }, { "*", "P" }, { "   ", "" } },
  { { "       ", "" }, { "|", "T" }, { "      ", "" } },
  { { "      ", "" }, { "/", "T" }, { "       ", "" } },
  { { "     ", "" }, { "/", "T" }, { "        ", "" } },
  { { "     ", "" }, { "|", "T" }, { "        ", "" } },
  { { "---", "H" }, { "_/ \\_", "T" }, { "------", "H" } },
}

local ascii_well_rows = {
  { { "         ", "" } },
  { { "         ", "" } },
  { { "         ", "" } },
  { { "         ", "" } },
  { { "         ", "" } },
  { { "  ", "" }, { "\\ \\", "B" }, { "  ", "" }, { "*", "R" }, { " ", "" } },
  { { "   ", "" }, { "\\=\\", "B" }, { " ", "" }, { ".", "R" }, { " ", "" } },
  { { ".--\\-\\--.", "B" } },
  { { " ", "" }, { "|__|__|", "W" }, { " ", "" } },
  { { "-", "H" }, { "|__|__|", "W" }, { "-", "H" } },
}

-- The large scene has an 18-row tree (26 cells) and well (18 cells).
local large_tree_rows = {
  { { "                          ", "" } },
  { { "    ", "" }, { "⢀⣐⣺⣿⣿⣿⣿⣿⣿⣿⣿⣗⣂⡀", "G" }, { "        ", "" } },
  {
    { "    ", "" },
    { "⢨⣽⣿⣿⣿⣿⣿⣿⣿", "G" },
    { "⣿⣿", "R" },
    { "⣿⣯⣥⣤⣤⣤⣤⣄⡀", "G" },
    { "  ", "" },
  },
  {
    { "       ", "" },
    { "⠘⠛⠛⠛⠛⠛⠻⢷⣾⣿⣿⣿⣿⣿⣿", "G" },
    { "⣿⣶", "R" },
    { "⠦", "G" },
    { " ", "" },
  },
  {
    { "  ", "" },
    { "⢀⣀", "G" },
    { "⣀⣀", "R" },
    { "⣀⣀⣀⡀", "G" },
    { "⣴⡧", "T" },
    { "  ", "" },
    { "⠈⢉⣻", "G" },
    { "⠿", "T" },
    { "⠛⠛⠛⠛", "G" },
    { "⠛⠋", "R" },
    { "  ", "" },
  },
  {
    { " ", "" },
    { "⣬⣿⣿", "G" },
    { "⣿⣿⣿", "R" },
    { "⣿⣿⣿", "G" },
    { "⣿⡇⣀⠔⠋⠁", "T" },
    { "          ", "" },
  },
  {
    { "  ", "" },
    { "⠘⠛⠛", "G" },
    { "⠻⣟", "T" },
    { "⠛⠛", "R" },
    { "⢻⣿⣿⢯", "T" },
    { "⣶⣶⣶⣶⣶⡤", "G" },
    { "       ", "" },
  },
  { { "      ", "" }, { "⠈⢳⡀⢸⣿", "T" }, { "⠙⠛⢿⡿⣿⠿⠿⠛⠋", "G" }, { "      ", "" } },
  { { "     ", "" }, { "⢤⣿", "G" }, { "⣿⣿", "R" }, { "⣿⣯⣤⠞⠁", "T" }, { "            ", "" } },
  { { "       ", "" }, { "⠁", "R" }, { "⢫⣿⡟⠁", "T" }, { "              ", "" } },
  { { "        ", "" }, { "⠈⣿⡇", "T" }, { "               ", "" } },
  { { "         ", "" }, { "⣿⣧", "T" }, { "               ", "" } },
  { { "         ", "" }, { "⣼⣿", "T" }, { "               ", "" } },
  { { "        ", "" }, { "⢠⣿⡇", "T" }, { "               ", "" } },
  { { "        ", "" }, { "⣸⣿⠁", "T" }, { "               ", "" } },
  { { "       ", "" }, { "⣼⣿⣿⠁", "T" }, { "               ", "" } },
  { { "     ", "" }, { "⣀⣠⣿⣿⣯⣄⡀", "T" }, { "              ", "" } },
  {
    { "⠤⠤⠤⠄", "H" },
    { "⠚⠛⠻⣿⡿⠉⠛⠛⠂", "T" },
    { "⠤⠤⠤⠤⠤⠤⠤⠤⠤⠤⠤⠤⠤", "H" },
  },
}

local large_well_rows = {
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "         ", "" }, { "⡀", "B" }, { "        ", "" } },
  { { "     ", "" }, { "⢧⢀⣀⣀⣧", "B" }, { "        ", "" } },
  {
    { "     ", "" },
    { "⠸⡍", "B" },
    { "  ", "" },
    { "⠘⡆", "B" },
    { "  ", "" },
    { "⠰⠂", "R" },
    { "   ", "" },
  },
  { { "      ", "" }, { "⢳⠚⠉⠉⢳", "B" }, { "       ", "" } },
  { { "      ", "" }, { "⠘⡦⠒⠒⠚⡇", "B" }, { "⡒", "R" }, { "     ", "" } },
  {
    { "  ", "" },
    { "⢰⠒⠉⠉", "B" },
    { " ", "" },
    { "⠱", "B" },
    { "   ", "" },
    { "⠉⠈⠉⠑⢲", "B" },
    { "  ", "" },
  },
  { { "  ", "" }, { "⢸", "W" }, { "⠿⣶⣶⣤⣤⣤⣤⣭⣤⣴⣶⡾", "B" }, { "⢿", "W" }, { "  ", "" } },
  { { "  ", "" }, { "⢸⠒⢲⠒⠓⢻", "W" }, { "⠛", "B" }, { "⠟⢻⠓⠓⢲⠒⢺", "W" }, { "  ", "" } },
  { { "  ", "" }, { "⢸⠒⠺⠤⡤⠼⠤⡤⠼⠤⡤⠼⠒⢺", "W" }, { "  ", "" } },
  { { "⠤⠤", "H" }, { "⠜⠒⠢⠤⠥⠤⠤⠥⠤⠤⠥⠤⠒⠚", "W" }, { "⠤⠤", "H" } },
}

local large_ascii_tree_rows = {
  { { "                          ", "" } },
  { { "         ", "" }, { "_..---.._", "G" }, { "        ", "" } },
  {
    { "      ", "" },
    { ".-' ", "G" },
    { "*", "R" },
    { "   ", "" },
    { "*", "R" },
    { "   ", "" },
    { "'-._", "G" },
    { "    ", "" },
  },
  {
    { "    ", "" },
    { ".'  ", "G" },
    { "*", "R" },
    { "   ", "" },
    { ".---.   ", "G" },
    { "*", "R" },
    { " ", "" },
    { "'-.", "G" },
    { " ", "" },
  },
  { { "    ", "" }, { "'------'", "G" }, { "  ", "" }, { "/  ", "T" }, { "'------'", "G" }, { " ", "" } },
  { { "   ", "" }, { "_..._", "G" }, { "     ", "" }, { "/", "T" }, { "            ", "" } },
  {
    { " ", "" },
    { ".' ", "G" },
    { "*", "R" },
    { "   ", "" },
    { "'-._", "G" },
    { "/", "T" },
    { "    ", "" },
    { "_..---.", "G" },
    { "  ", "" },
  },
  {
    { "/  ", "G" },
    { "*", "R" },
    { "  ", "" },
    { "._    ", "G" },
    { "`--", "T" },
    { ".'  ", "G" },
    { "*", "R" },
    { "   ", "" },
    { "_)", "G" },
    { " ", "" },
  },
  {
    { "'----'", "G" },
    { "  ", "" },
    { "\\    /", "T" },
    { "   ", "" },
    { "*", "R" },
    { "  ", "" },
    { ".-'", "G" },
    { "   ", "" },
  },
  {
    { "  ", "" },
    { ".--", "G" },
    { "*", "R" },
    { "---", "G" },
    { "\\  /", "T" },
    { "'-----'", "G" },
    { "      ", "" },
  },
  { { " ", "" }, { "(  ", "G" }, { "*", "R" }, { "  ", "" }, { "_..", "G" }, { "\\/", "T" }, { "              ", "" } },
  { { "  ", "" }, { "'--'", "G" }, { "    ", "" }, { "||", "T" }, { "              ", "" } },
  { { "           ", "" }, { "\\\\", "T" }, { "             ", "" } },
  { { "           ", "" }, { "/|", "T" }, { "             ", "" } },
  { { "          ", "" }, { "/ /", "T" }, { "             ", "" } },
  { { "         ", "" }, { "/ /", "T" }, { "              ", "" } },
  { { "        ", "" }, { "/  \\_", "T" }, { "             ", "" } },
  { { "-----", "H" }, { "._/_.\\__\\", "T" }, { "------------", "H" } },
}

local large_ascii_well_rows = {
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "                  ", "" } },
  { { "     ", "" }, { "\\   \\", "B" }, { "   ", "" }, { "*", "R" }, { "    ", "" } },
  { { "      ", "" }, { "\\===\\", "B" }, { "    ", "" }, { ".", "R" }, { "  ", "" } },
  { { "       ", "" }, { "\\===\\", "B" }, { "  ", "" }, { "*", "R" }, { "   ", "" } },
  { { "  ", "" }, { ".-----\\===\\--.", "B" }, { "  ", "" } },
  { { " ", "" }, { "/_______\\___\\__\\", "B" }, { " ", "" } },
  { { " ", "" }, { "|__|___|__|____|", "W" }, { " ", "" } },
  { { " ", "" }, { "|____|___|___|_|", "W" }, { " ", "" } },
  { { "-", "H" }, { "|______________|", "W" }, { "-", "H" } },
}

local unicode_art = {
  tree = tree_rows,
  well = well_rows,
  logo = {
    "┏━┓ ━━┓ ┏━┓ ┃   ┏━━ ┏━┓",
    "┣━┫ ┏━┛ ┣━┫ ┃   ┣━  ┣━┫",
    "╹ ╹ ┗━━ ╹ ╹ ┗━━ ┗━━ ╹ ╹",
  },
  large = {
    tree = large_tree_rows,
    well = large_well_rows,
    logo = {
      "┏━━━━━┓ ━━━━━━┓ ┏━━━━━┓ ┃       ┏━━━━━━ ┏━━━━━┓",
      "┃     ┃     ┏━┛ ┃     ┃ ┃       ┃       ┃     ┃",
      "┣━━━━━┫   ┏━┛   ┣━━━━━┫ ┃       ┣━━━━━  ┣━━━━━┫",
      "┃     ┃ ┏━┛     ┃     ┃ ┃       ┃       ┃     ┃",
      "╹     ╹ ┗━━━━━━ ╹     ╹ ┗━━━━━━ ┗━━━━━━ ╹     ╹",
    },
  },
  flower = "❀",
  blossom = "✿",
  star = "✦",
  dot = "·",
  line = "─",
  separator = " · ",
}
local ascii_art = {
  tree = ascii_tree_rows,
  well = ascii_well_rows,
  logo = {
    "+-+ --+ +-+ |   +-- +-+",
    "+-+ +-+ +-+ |   +-  +-+",
    "| | +-- | | +-- +-- | |",
  },
  large = {
    tree = large_ascii_tree_rows,
    well = large_ascii_well_rows,
    logo = {
      "+-----+ ------+ +-----+ |       +------ +-----+",
      "|     |     +-+ |     | |       |       |     |",
      "+-----+   +-+   +-----+ |       +-----+ +-----+",
      "|     | +-+     |     | |       |       |     |",
      "|     | +------ |     | +------ +------ |     |",
    },
  },
  flower = "*",
  blossom = "*",
  star = "*",
  dot = ".",
  line = "-",
  separator = " - ",
}

local art_groups = {
  G = "AzaleaWelcomeTreeLeaf",
  T = "AzaleaWelcomeTreeTrunk",
  R = "AzaleaWelcomePetal",
  P = "AzaleaWelcomePetal",
  B = "AzaleaWelcomeWellRim",
  W = "AzaleaWelcomeWellWall",
  H = "AzaleaWelcomeHorizon",
}
local petal_group = "AzaleaWelcomePetal"
local logo_group = "AzaleaWelcomeLogo"
local title = "Azalea.nvim"
local shortcuts = {
  { "Space ff", "Find files" },
  { "Space fg", "Search text" },
  { "Space e", "Project tree" },
  { "Space ?", "Show shortcuts" },
}

local function append_art(parts, chunks, column)
  for _, chunk in ipairs(chunks) do
    local text, role = chunk[1], chunk[2]
    parts[#parts + 1] = { column, text, art_groups[role] }
    column = column + display_width(text)
  end
end

local function subtitle_row(art, version, center_width)
  local title_width = display_width(title)
  -- The formatted version is ASCII, so its byte count is also its display width.
  local version_budget = math.max(0, center_width - title_width - display_width(art.separator))
  local subtitle = art.separator .. version:sub(1, version_budget)
  local subtitle_left = math.floor((center_width - title_width - display_width(subtitle)) / 2)
  return {
    { subtitle_left, title, "AzaleaWelcomeTitle" },
    { subtitle_left + title_width, subtitle, "AzaleaWelcomeVersion" },
  }
end

local function scene_rows(art, tree_width, center_width, center)
  local rows = {}
  for i, center_row in ipairs(center) do
    local parts = {}
    append_art(parts, art.tree[i], 0)
    for _, part in ipairs(center_row) do
      parts[#parts + 1] = { tree_width + part[1], part[2], part[3] }
    end
    append_art(parts, art.well[i], tree_width + center_width)
    rows[i] = parts
  end
  return rows
end

local function append_shortcut_grid(rows, first_col, second_col, action_offset)
  local scene_height = #rows
  rows[scene_height + 1], rows[scene_height + 2] = {}, {}
  for i = 1, 2 do
    local first, second = shortcuts[i], shortcuts[i + 2]
    rows[scene_height + 2 + i] = {
      { first_col, first[1], "AzaleaWelcomeKey" },
      { first_col + action_offset, first[2], "AzaleaWelcomeAction" },
      { second_col, second[1], "AzaleaWelcomeKey" },
      { second_col + action_offset, second[2], "AzaleaWelcomeAction" },
    }
  end
end

local function standard_rows(art, version)
  local center_width = 29
  local center = {
    {},
    { { 1, art.flower, petal_group }, { 14, art.dot, petal_group } },
    { { 7, art.star, petal_group }, { 24, art.blossom, petal_group } },
    { { 3, art.logo[1], logo_group } },
    { { 3, art.logo[2], logo_group }, { 28, art.dot, petal_group } },
    { { 3, art.logo[3], logo_group } },
    {},
    subtitle_row(art, version, center_width),
    { { 23, art.flower, petal_group } },
    { { 0, string.rep(art.line, center_width), "AzaleaWelcomeHorizon" } },
  }

  local rows = scene_rows(art, 14, center_width, center)
  append_shortcut_grid(rows, 2, 26, 10)
  return rows
end

local function large_rows(art, version)
  local center_width = 54
  local logo = art.large.logo
  local center = {
    {},
    { { 2, art.flower, petal_group }, { 22, art.dot, petal_group } },
    { { 10, art.star, petal_group }, { 37, art.blossom, petal_group } },
    { { 45, art.dot, petal_group } },
    {},
    { { 3, logo[1], logo_group } },
    { { 3, logo[2], logo_group } },
    { { 3, logo[3], logo_group }, { 53, art.dot, petal_group } },
    { { 3, logo[4], logo_group } },
    { { 3, logo[5], logo_group } },
    {},
    {},
    subtitle_row(art, version, center_width),
    {},
    { { 42, art.flower, petal_group } },
    { { 49, art.dot, petal_group } },
    {},
    { { 0, string.rep(art.line, center_width), "AzaleaWelcomeHorizon" } },
  }
  local rows = scene_rows(art.large, 26, center_width, center)
  append_shortcut_grid(rows, 21, 52, 11)
  return rows
end

local function compact_rows(art, version, width)
  local version_budget = math.max(0, width - 2 - display_width(title) - 1)
  version = version:sub(1, version_budget)
  local rows = {
    {
      { 0, art.blossom, petal_group },
      { 2, title, "AzaleaWelcomeTitle" },
      { width - display_width(version), version, "AzaleaWelcomeVersion" },
    },
    { { 0, string.rep(art.line, width), "AzaleaWelcomeRule" } },
    {},
  }
  for _, shortcut in ipairs(shortcuts) do
    rows[#rows + 1] = {
      { 0, shortcut[1], "AzaleaWelcomeKey" },
      { 15, shortcut[2], "AzaleaWelcomeAction" },
    }
  end
  return rows
end

local function single_cell_glyphs(rows)
  local checked = {}
  for _, row in ipairs(rows) do
    for _, part in ipairs(row) do
      -- Match each UTF-8 lead byte and its continuation bytes, skipping ASCII.
      for glyph in part[2]:gmatch("[\194-\244][\128-\191]*") do
        if not checked[glyph] then
          if display_width(glyph) ~= 1 then
            return false
          end
          checked[glyph] = true
        end
      end
    end
  end
  return true
end

local function render_row(parts, left, width)
  if #parts == 0 then
    return {}
  end

  local row = { { string.rep(" ", left) } }
  local column = 0
  for _, part in ipairs(parts) do
    local target, text, group = part[1], part[2], part[3]
    if target > column then
      row[#row + 1] = { string.rep(" ", target - column) }
    end
    row[#row + 1] = { text, group }
    column = target + display_width(text)
  end
  if column < width then
    row[#row + 1] = { string.rep(" ", width - column) }
  end
  return row
end

function M.layout(width, height, version, opts)
  if width < 36 or height < 12 then
    return nil
  end

  local block_width, build_rows = 34, compact_rows
  if width >= 106 and height >= 30 then
    block_width, build_rows = 98, large_rows
  elseif width >= 56 and height >= 19 then
    block_width, build_rows = 52, standard_rows
  end
  version = version or vim.version()
  local version_text = ("Neovim %d.%d.%d"):format(version.major, version.minor, version.patch)

  local rows
  if vim.o.encoding:lower() == "utf-8" and not (opts and opts.ascii == true) then
    rows = build_rows(unicode_art, version_text, block_width)
  end
  if not rows or not single_cell_glyphs(rows) then
    rows = build_rows(ascii_art, version_text, block_width)
  end

  local left = math.max(0, math.floor((width - block_width) / 2))
  local top = math.max(0, math.floor((height - 1 - #rows) / 2))
  local lines = {}
  for i = 1, height - 1 do
    local parts = rows[i - top]
    lines[i] = parts and render_row(parts, left, block_width) or {}
  end
  return lines
end

-- A virtual introduction leaves the very first keystroke, undo and buffer
-- contents entirely to Neovim. Never draw over a file, stdin or a session.
local function show()
  if
    vim.fn.argc() ~= 0
    or vim.o.shortmess:find("I", 1, true)
    or #api.nvim_list_uis() == 0
    or #api.nvim_list_wins() ~= 1
    or vim.bo.buftype ~= ""
    or api.nvim_buf_get_name(0) ~= ""
    or vim.bo.modified
    or api.nvim_buf_line_count(0) ~= 1
    or api.nvim_get_current_line() ~= ""
  then
    return
  end
  local buf = api.nvim_get_current_buf()
  vim.opt.shortmess:append("I")
  local ns = api.nvim_create_namespace("AzaleaWelcome")
  local group = api.nvim_create_augroup("AzaleaWelcome", { clear = true })
  local dismissed = false
  local function draw()
    if dismissed or not api.nvim_buf_is_valid(buf) or api.nvim_get_current_buf() ~= buf then
      return
    end
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    vim.b[buf].azalea_welcome = nil
    local lines = M.layout(api.nvim_win_get_width(0), api.nvim_win_get_height(0))
    if lines then
      api.nvim_buf_set_extmark(buf, ns, 0, 0, { virt_lines = lines, virt_lines_leftcol = true })
      vim.b[buf].azalea_welcome = true
    end
  end
  draw()
  api.nvim_create_autocmd("VimResized", { group = group, callback = draw })
  local function dismiss()
    if dismissed then
      return
    end
    dismissed = true
    vim.on_key(nil, ns)
    if api.nvim_buf_is_valid(buf) then
      vim.b[buf].azalea_welcome = nil
      api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    end
    pcall(api.nvim_del_augroup_by_id, group)
  end
  vim.on_key(function(_, typed)
    if typed ~= "" then
      dismiss()
    end
  end, ns)
  api.nvim_create_autocmd(
    { "InsertEnter", "TextChanged", "BufLeave", "BufFilePre", "BufReadPre", "WinLeave", "BufWipeout" },
    { group = group, buffer = buf, callback = dismiss }
  )
end

function M.setup()
  for _, arg in ipairs(vim.v.argv) do
    if arg == "-" or arg:match("^%+") or arg:match("^%-[cStq]") or arg == "--cmd" then
      return
    end
  end
  api.nvim_create_autocmd("VimEnter", { once = true, callback = show })
end

return M
