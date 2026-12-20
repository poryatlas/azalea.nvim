-- A change of focus leaves the original buffer visible in its own window.
local api = vim.api
local ordinary = vim.env.HOME .. "/ordinary.txt"
local guarded = vim.env.HOME .. "/guarded.txt"
assert(vim.fn.writefile({ "ordinary" }, ordinary) == 0)
vim.cmd.edit(ordinary)
local other = api.nvim_get_current_win()
vim.wo.foldenable, vim.wo.cursorline = true, true
vim.cmd.split()
local reader = api.nvim_get_current_win()

for _, plain in ipairs({ true, false }) do
  local rows = plain and { "plain" } or vim.fn["repeat"]({ "large" }, 25000)
  assert(vim.fn.writefile(rows, guarded) == 0)
  if plain then
    vim.cmd.AzaleaPlainRead(guarded)
  else
    vim.cmd.edit(guarded)
  end
  local buf = api.nvim_get_current_buf()
  assert(plain and vim.b.azalea_plain_read or not plain and vim.b.azalea_largefile)
  local function check_windows()
    assert(api.nvim_win_get_buf(reader) == buf)
    assert(not vim.wo[reader].cursorline, "focus change restored cursorline in a guarded window")
    assert(vim.wo[reader].foldenable == not plain, "focus change altered folding in a guarded window")
    assert(vim.wo[other].foldenable and vim.wo[other].cursorline, "reading options leaked into the normal window")
  end
  check_windows()
  api.nvim_set_current_win(other)
  check_windows()
  api.nvim_set_current_win(reader)
  check_windows()
  assert(vim.fn.writefile({ "small" }, guarded) == 0)
  vim.cmd.edit()
  assert(not vim.b.azalea_plain_read and not vim.b.azalea_largefile)
  assert(vim.wo.foldenable and vim.wo.cursorline and vim.bo.modifiable and not vim.bo.readonly)
end
vim.cmd.close()

-- A named edit in another split can reuse a plain buffer without a new read.
-- Restore the whole buffer, keeping automatic deferrals on large files.
for _, large in ipairs({ false, true }) do
  local path = vim.env.HOME .. (large and "/large.lua" or "/ordinary.lua")
  assert(vim.fn.writefile(vim.fn["repeat"]({ "--" }, large and 25000 or 1), path) == 0)
  vim.cmd.AzaleaPlainRead(path)
  local buf = api.nvim_get_current_buf()
  vim.cmd.split()
  local second = api.nvim_get_current_win()
  assert(vim.b.azalea_plain_read and not vim.wo.foldenable and not vim.wo[other].foldenable)
  vim.cmd.edit(ordinary)
  api.nvim_set_current_win(other)
  assert(vim.b.azalea_plain_read and not vim.bo.modifiable and not vim.wo.foldenable)
  api.nvim_set_current_win(second)
  vim.cmd.edit(path)
  assert(api.nvim_get_current_buf() == buf and api.nvim_win_get_buf(other) == buf)
  assert(not vim.b.azalea_plain_read and vim.bo.modifiable and not vim.bo.readonly)
  assert(vim.bo.filetype == "lua" and (vim.bo.syntax == "lua" or vim.treesitter.highlighter.active[buf]))
  for _, win in ipairs({ other, second }) do
    assert(vim.wo[win].foldenable and vim.wo[win].cursorline == not large)
  end
  vim.cmd.close()
  vim.cmd.edit(ordinary)
end

-- A named :edit can reuse a modified buffer, even through a symlink.
-- A bang in a different window must not discard or freeze those edits.
local alias = vim.env.HOME .. "/guarded-link.txt"
assert(vim.uv.fs_symlink(guarded, alias))
vim.cmd.split()
vim.cmd.edit(guarded)
local dirty, dirty_win = api.nvim_get_current_buf(), api.nvim_get_current_win()
api.nvim_buf_set_lines(dirty, 0, -1, false, { "unsaved" })
api.nvim_set_current_win(other)
local function refuse(path, bang)
  local notify, warning = vim.notify
  vim.notify = function(message, level)
    if level == vim.log.levels.WARN then
      warning = message
    end
  end
  local ok, err = pcall(vim.cmd.AzaleaPlainRead, { args = { path }, bang = bang })
  vim.notify = notify
  assert(ok, err)
  assert(warning and warning:find("unsaved"), "expected a warning about the target's unsaved changes")
  assert(api.nvim_get_current_win() == other and api.nvim_buf_get_name(0) == ordinary)
  assert(vim.bo[dirty].modified and vim.bo[dirty].modifiable and not vim.bo[dirty].readonly)
  assert(not vim.b[dirty].azalea_plain_read and api.nvim_buf_get_lines(dirty, 0, 1, false)[1] == "unsaved")
end
refuse(guarded, false)
api.nvim_win_hide(dirty_win)
refuse(alias, false)
refuse(alias, true)
vim.cmd.edit(guarded)
vim.cmd("AzaleaPlainRead!")
assert(vim.b.azalea_plain_read and not vim.bo.modified and vim.fn.getline(1) == "small")

-- The outer command already expanded the file argument once.
local literal = vim.env.HOME .. "/progress 50%.txt"
assert(vim.fn.writefile({ "literal path" }, literal) == 0)
vim.cmd("AzaleaPlainRead " .. vim.fn.fnameescape(literal))
assert(api.nvim_buf_get_name(0) == literal and vim.b.azalea_plain_read and vim.fn.getline(1) == "literal path")
vim.cmd.edit(ordinary)
