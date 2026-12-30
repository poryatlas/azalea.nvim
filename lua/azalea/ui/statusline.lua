local M = {}
local line = require("mini.statusline")
local ui = require("azalea.ui")
local stages = { ["0"] = "Index", ["1"] = "Base", ["2"] = "Ours", ["3"] = "Theirs" }

local function escape(text)
  return (text:gsub("%%", "%%%%"))
end

local function label()
  local ft = vim.bo.filetype
  local name = vim.api.nvim_buf_get_name(0)
  if vim.b.azalea_welcome then
    return "Ready"
  elseif ft == "fugitive" then
    return "Git status"
  elseif vim.startswith(name, "fugitive://") then
    return (stages[name:match("//([0-3])/")] or "Git") .. "  %t%m%r"
  elseif ft == "oil" then
    return "Files  " .. escape(name:match("([^/]+)/?$") or "/") .. "%m"
  elseif ft == "aerial" then
    return "Outline"
  elseif vim.b.azalea_terminal then
    return "Shell"
  end

  local short = line.is_truncated(65) or vim.bo.buftype == "terminal"
  local path = short and "%t" or "%f"
  if not short and vim.bo.buftype == "" and name ~= "" then
    -- Oil can leave %f absolute after a rename. Use the rendered window's
    -- local directory, keeping literal $ and % in the filename intact.
    local prefix = vim.fn.getcwd(0):gsub("/$", "") .. "/"
    if vim.startswith(name, prefix) then
      path = escape(vim.fn.strtrans(name:sub(#prefix + 1)))
    end
  end
  local large = vim.bo.buftype == "" and vim.b.azalea_largefile
  return path .. "%m%r" .. (large and " [Large]" or "")
end

local function active()
  local mode, hl = line.section_mode({ trunc_width = 76 })
  local right = line.is_truncated(90) and "%l:%v" or "Ln %l  Col %v"
  local name, context = label(), ""
  if vim.b.azalea_welcome then
    right = "i  Edit    :q  Quit"
  elseif vim.b.azalea_terminal then
    right = vim.fn.mode() == "t" and [[Ctrl-\ Ctrl-N  Normal]] or "Space tt  Hide"
  elseif not line.is_truncated(80) then
    local width = vim.api.nvim_win_get_width(0) - vim.fn.strdisplaywidth(name)
    context = escape(require("azalea.reading").context(math.min(56, width - 58)))
  end
  return line.combine_groups({
    { hl = hl, strings = { mode } },
    { hl = "MiniStatuslineDevinfo", strings = { escape(line.section_git({ trunc_width = 100 })) } },
    "%<",
    { hl = "MiniStatuslineFilename", strings = { name, context } },
    "%=",
    {
      hl = "MiniStatuslineDevinfo",
      strings = {
        ui.status_segment(),
        line.section_diagnostics({ trunc_width = 60 }),
        line.section_lsp({ trunc_width = 75 }),
      },
    },
    { hl = hl, strings = { right } },
  })
end

function M.setup()
  ui.statusline_active = active
  line.setup({
    content = {
      active = active,
      inactive = function()
        return "%#MiniStatuslineInactive# " .. label() .. " %="
      end,
    },
    use_icons = require("azalea.config").options.icon_style == "glyph",
  })
  vim.o.showmode = false
end

return M
