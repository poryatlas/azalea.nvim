-- This guide is built only on request. Use the descriptions on installed
-- mappings so buffer-local and opt-in actions are represented accurately.
local M = {}
local native = {
  { "Ctrl-O / Ctrl-I", "Go back / forward in the jump list" },
  { "Ctrl-^", "Switch to the alternate file" },
  { "Ctrl-W s / v", "Split horizontally / vertically" },
  { "Ctrl-W h j k l", "Move to another window" },
  { "ma / `a", "Set / return to mark a" },
  { "K", "Show documentation" },
  { "grr / gri", "List references / implementations" },
  { "za / zM / zR", "Toggle / close all / open all folds" },
  { "[d / ]d", "Previous / next diagnostic" },
  { "Ctrl-Y / Ctrl-E", "Accept / cancel completion", "i" },
  { "Ctrl-N / Ctrl-P", "Next / previous completion", "i" },
}
local examples = {
  { "ciw", "Replace the word under the cursor" },
  { "ci(", "Change text inside parentheses" },
  { "cif", "Change inside a function (requires Tree-sitter text objects)" },
  { "3dd", "Delete three lines" },
  { ":%s/old/new/gc", "Confirm each replacement in this file" },
}

function M.entries(level)
  local rows, seen = {}, {}
  for _, mode in ipairs({ "n", "x" }) do
    local maps = vim.api.nvim_buf_get_keymap(0, mode)
    vim.list_extend(maps, vim.api.nvim_get_keymap(mode))
    for _, map in ipairs(maps) do
      local key = map.lhs:gsub("^<Space>", " ")
      local window = mode == "n" and key:match("^<C%-[HJKL]>$")
      if not seen[mode .. key] then
        seen[mode .. key] = true
        if map.desc and (key:match("^ .") or key:match("^gs.") or key == "-" or key == "gd" or window) then
          rows[#rows + 1] = { key:gsub("^ ", "Space "), map.desc, mode }
        end
      end
    end
  end
  table.sort(rows, function(a, b)
    return a[1] .. a[3] < b[1] .. b[3]
  end)
  if level ~= "minimal" then
    vim.list_extend(rows, native)
    if vim.fn.maparg("gd", "n") == "" then
      rows[#rows + 1] = { "gd", "Go to local declaration" }
    end
  end
  if level == "extended" then
    vim.list_extend(rows, examples)
  end
  return rows
end

function M.open()
  local level = require("azalea.config").options.keyhelp.level
  vim.ui.select(M.entries(level), {
    prompt = "Shortcut guide (" .. level .. ")",
    format_item = function(row)
      return ("%s  %-20s %s"):format(row[3] or "n", row[1], row[2])
    end,
  }, function(row)
    if row then
      vim.api.nvim_echo({ { row[1] .. "  ", "Special" }, { row[2] } }, false, {})
    end
  end)
end

return M
