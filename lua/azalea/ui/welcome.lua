local M = {}
local api = vim.api
local shortcuts = {
  { "Space ff", "Find files" },
  { "Space fg", "Search text" },
  { "Space e", "Project tree" },
  { "Space ?", "Show shortcuts" },
}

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
  local function draw()
    local width, height = api.nvim_win_get_width(0), api.nvim_win_get_height(0)
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    vim.b[buf].azalea_welcome = nil
    if width < 36 or height < 12 then
      return
    end
    local lines = {}
    local function row(text, hl, tail)
      local pad = math.floor((width - #text - #(tail or "")) / 2)
      local chunks = { { string.rep(" ", pad) }, { text, hl } }
      if tail then
        table.insert(chunks, { tail, "Normal" })
      end
      table.insert(lines, chunks)
    end
    local version = vim.version()
    local logo = height >= 19 and width >= 42
    for _ = 1, math.floor((height - (logo and 13 or 8)) / 2) do
      table.insert(lines, {})
    end
    if logo then
      row([[    ___              __          ]], "Title")
      row([[   /   | ____  ____ / /__  ____ _]], "Title")
      row([[  / /| |/_  / / __ `/ / _ \/ __ `/]], "Title")
      row([[ / ___ | / /_/ /_/ / /  __/ /_/ / ]], "Title")
      row([[/_/  |_|/___/\__,_/_/\___/\__,_/  ]], "Title")
      table.insert(lines, {})
    end
    row("Azalea.nvim", "Special", ("    Neovim %d.%d.%d"):format(version.major, version.minor, version.patch))
    table.insert(lines, {})
    for _, item in ipairs(shortcuts) do
      row(("%-12s"):format(item[1]), "Function", ("%-16s"):format(item[2]))
    end
    while #lines < height - 1 do
      table.insert(lines, {})
    end
    api.nvim_buf_set_extmark(buf, ns, 0, 0, { virt_lines = lines })
    vim.b[buf].azalea_welcome = true
  end
  draw()
  api.nvim_create_autocmd("VimResized", { group = group, callback = draw })
  local function dismiss()
    vim.on_key(nil, ns)
    vim.b[buf].azalea_welcome = nil
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    api.nvim_del_augroup_by_id(group)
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
