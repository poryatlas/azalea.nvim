-- Both native colors and Catppuccin provide these links. Devon reapplies them
-- on ColorScheme and respects any highlights already set by the user.
local glyphs = require("azalea.config").options.icon_style == "glyph"
return {
  border = "rounded",
  help_key = "g?",
  icons = { preset = glyphs and "nerd" or "ascii" },
  highlights = {
    DevonNormal = "NormalFloat",
    DevonBorder = "FloatBorder",
    DevonBorderActive = "DiagnosticInfo",
    DevonTitle = "FloatTitle",
    DevonHeader = "Title",
    DevonKey = "Special",
    DevonAccent = "Function",
    DevonMatch = "IncSearch",
    DevonMuted = "Comment",
    DevonOk = "DiagnosticOk",
    DevonWarn = "DiagnosticWarn",
    DevonError = "DiagnosticError",
  },
}
