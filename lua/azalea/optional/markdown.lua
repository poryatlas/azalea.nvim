-- Cover nested, named marker maps too. A deep merge with {} would leave
-- upstream's per-site and per-callout Nerd Font icons in place.
return function()
  local defaults = require("render-markdown").default
  local opts = {
    heading = {
      icons = { "# ", "## ", "### ", "#### ", "##### ", "###### " },
      signs = { "#" },
      above = "-",
      below = "-",
    },
    bullet = { icons = { "*", "-", "+" } },
    checkbox = { checked = { icon = "[x] " }, unchecked = { icon = "[ ] " }, custom = { todo = { rendered = "[-] " } } },
    link = {
      footnote = { icon = "^", superscript = false },
      wiki = { icon = "-> " },
      email = "@ ",
      image = "img ",
      hyperlink = "-> ",
      custom = {},
    },
    callout = {},
    code = { language_icon = false, language_border = "|", above = "-", below = "-" },
    dash = { icon = "-" },
    quote = { icon = ">" },
    indent = { icon = "|" },
    pipe_table = { border = { "+", "+", "+", "+", "+", "+", "+", "+", "+", "|", "-" }, alignment_indicator = "=" },
  }
  for name, callout in pairs(defaults.callout) do
    opts.callout[name] = { rendered = callout.raw }
  end
  for name in pairs(defaults.link.custom) do
    opts.link.custom[name] = { icon = "-> " }
  end
  return opts
end
