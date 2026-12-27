local M = {}
local api = vim.api

-- The bundled matchparen has no buffer-local switch. Gate only its native
-- highlighting callbacks, preserving cleanup, other plugins and % navigation.
local guarded_highlight
local function guard_matchparen()
  if vim.fn.exists("#matchparen") == 0 then
    return
  end
  -- Neovim 0.13 routes both autocmds and :DoMatchParen through this Lua
  -- function. The command can visit windows other than the current one.
  local native = package.loaded["nvim.matchparen"]
  if native and type(native.highlight_matching_pair) == "function" and type(native.remove_matches) == "function" then
    local highlight = native.highlight_matching_pair
    if highlight ~= guarded_highlight then
      guarded_highlight = function(win)
        local flags = vim.b[api.nvim_win_get_buf(win or 0)]
        if flags.azalea_largefile or flags.azalea_plain_read then
          return native.remove_matches(win)
        end
        return highlight(win)
      end
      native.highlight_matching_pair = guarded_highlight
    end
    return
  end
  -- Neovim 0.12 uses script-local Vimscript functions.
  local script = vim.fn.getscriptinfo({ name = "/plugin/matchparen.vim$" })[1]
  if not script then
    return
  end
  local call = "call <SNR>" .. script.sid .. "_Highlight_Matching_Pair()"
  local guarded = "if !get(b:, 'azalea_largefile', 0) && !get(b:, 'azalea_plain_read', 0) | " .. call .. " | endif"
  for _, ac in ipairs(api.nvim_get_autocmds({ group = "matchparen" })) do
    if ac.command:find("call s:Highlight_Matching_Pair()", 1, true) then
      api.nvim_clear_autocmds({ group = ac.group, event = ac.event, pattern = ac.pattern })
      api.nvim_create_autocmd(ac.event, {
        group = ac.group,
        pattern = ac.pattern,
        command = ac.event == "BufWinEnter" and "autocmd SafeState * ++once " .. guarded or guarded,
      })
    end
  end
end

local function restore_window(win)
  local saved = vim.w[win].azalea_read_options
  if saved then
    vim.wo[win][0].foldenable = saved.foldenable
    vim.wo[win][0].cursorline = saved.cursorline
    vim.w[win].azalea_read_options = nil
  end
end

local function adjust_window(win)
  local buf = api.nvim_win_get_buf(win)
  local flags = vim.b[buf]
  if not (flags.azalea_largefile or flags.azalea_plain_read) then
    return
  end
  local opts = vim.wo[win][0]
  if not vim.w[win].azalea_read_options then
    vim.w[win].azalea_read_options = { foldenable = opts.foldenable, cursorline = opts.cursorline }
  end
  if vim.w[win].paren_hl_on == 1 then
    for _, id in ipairs(vim.w[win].matchparen_ids or {}) do
      pcall(vim.fn.matchdelete, id, win)
    end
    vim.w[win].matchparen_ids = {}
    vim.w[win].paren_hl_on = 0
  end
  opts.cursorline = false
  if flags.azalea_plain_read then
    opts.foldenable = false
  end
end

local function restore_buffer(buf)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    restore_window(win)
  end
  if vim.b[buf].azalea_plain_read then
    vim.b[buf].azalea_plain_read = nil
    vim.bo[buf].modifiable = true
    vim.bo[buf].readonly = vim.fn.filewritable(api.nvim_buf_get_name(buf)) ~= 1
    vim.bo[buf].syntax = ""
    vim.bo[buf].filetype = ""
  end
end

local function before_read(ev)
  local buf = ev.buf
  restore_buffer(buf)
  local st = vim.uv.fs_stat(ev.file)
  local limits = require("azalea.config").options.largefile
  vim.b[buf].azalea_largefile = st and st.type == "file" and st.size >= limits.max_bytes
end

-- The renderer checks its ignore callback only on initial attachment.
-- Suspend only buffers it was rendering, leaving a user's buf_toggle off.
local function sync_markdown(buf)
  local markdown = package.loaded["render-markdown"]
  if not markdown then
    return
  end
  local flags = vim.b[buf]
  if flags.azalea_plain_read or flags.azalea_largefile then
    if markdown.get(buf) then
      -- A buffer can be explicitly enabled even with a disabled global default.
      flags.azalea_markdown_global = markdown.get()
      api.nvim_buf_call(buf, markdown.buf_disable)
    end
  elseif flags.azalea_markdown_global ~= nil then
    -- A global toggle while suspended already updated all attached buffers.
    local unchanged = flags.azalea_markdown_global == markdown.get()
    flags.azalea_markdown_global = nil
    if unchanged and not markdown.get(buf) then
      api.nvim_buf_call(buf, markdown.buf_enable)
    end
  end
end

local opening_plain = false

local function after_read(ev)
  local limits = require("azalea.config").options.largefile
  if api.nvim_buf_line_count(ev.buf) >= limits.max_lines then
    vim.b[ev.buf].azalea_largefile = true
  end
  if not opening_plain then
    sync_markdown(ev.buf)
  end
  for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
    adjust_window(win)
  end
end

local function plain_read(cmd)
  if vim.bo.modified and not cmd.bang then
    vim.notify("Save changes first or use :AzaleaPlainRead! to discard them", vim.log.levels.WARN)
    return
  end
  local file = cmd.fargs[1] or api.nvim_buf_get_name(0)
  local st = vim.uv.fs_stat(file)
  if not st or st.type ~= "file" then
    vim.notify("Choose a regular file for :AzaleaPlainRead", vim.log.levels.WARN)
    return
  end
  -- :edit[!] may reuse a different modified buffer without rereading it.
  -- Check file identity so a second name for that file cannot freeze edits.
  if cmd.fargs[1] then
    for _, buf in ipairs(vim.fn.getbufinfo({ bufmodified = 1 })) do
      if buf.bufnr ~= api.nvim_get_current_buf() then
        local target = vim.uv.fs_stat(buf.name)
        if target and target.dev == st.dev and target.ino == st.ino then
          vim.notify("The target has unsaved changes. Save or reload it first.", vim.log.levels.WARN)
          return
        end
      end
    end
  end
  local ignored = vim.o.eventignore
  vim.opt.eventignore:append({ "FileType", "Syntax" })
  opening_plain = true
  local ok, err = pcall(vim.cmd.edit, { args = cmd.fargs, bang = cmd.bang, magic = { file = false } })
  opening_plain = false
  vim.o.eventignore = ignored
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
    return
  end
  local buf = api.nvim_get_current_buf()
  vim.b[buf].azalea_plain_read = true
  sync_markdown(buf)
  -- A hidden, already attached buffer can be reused without a FileType event.
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, _uninitialized = true })) do
    if client.name == "clangd" or client.name == "ccls" then
      vim.lsp.buf_detach_client(buf, client.id)
    end
  end
  if package.loaded.gitsigns then
    package.loaded.gitsigns.detach(buf)
  end
  vim.treesitter.stop(buf)
  vim.bo.syntax = "OFF"
  vim.bo.readonly = true
  vim.bo.modifiable = false
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    adjust_window(win)
  end
end

function M.setup()
  local group = api.nvim_create_augroup("AzaleaReading", { clear = true })
  if vim.v.vim_did_enter == 1 then
    guard_matchparen()
  else
    api.nvim_create_autocmd("VimEnter", { group = group, once = true, callback = guard_matchparen })
  end
  api.nvim_create_autocmd("BufReadPre", { group = group, callback = before_read })
  api.nvim_create_autocmd("BufReadPost", { group = group, callback = after_read })
  -- A named edit can reuse a hidden or still-visible buffer without a read.
  -- BufWinEnter distinguishes that edit from a focus change or a bare split.
  api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    nested = true,
    callback = function(ev)
      if vim.b[ev.buf].azalea_plain_read and not opening_plain then
        restore_buffer(ev.buf)
        vim.bo[ev.buf].filetype = vim.filetype.match({ buf = ev.buf }) or ""
        after_read(ev)
      else
        adjust_window(api.nvim_get_current_win())
      end
    end,
  })
  -- A split inherits the already-deferred options, but not the w: snapshot.
  api.nvim_create_autocmd("WinNew", {
    group = group,
    callback = function()
      local previous = vim.fn.win_getid(vim.fn.winnr("#"))
      if previous ~= 0 and api.nvim_win_get_buf(previous) == api.nvim_get_current_buf() then
        vim.w.azalea_read_options = vim.w[previous].azalea_read_options
      end
    end,
  })
  -- A focus change to another buffer fires BufLeave before WinLeave.
  -- Reapply deferrals to the departing window when it still shows this file.
  api.nvim_create_autocmd({ "WinEnter", "WinLeave" }, {
    group = group,
    callback = function()
      adjust_window(api.nvim_get_current_win())
    end,
  })
  api.nvim_create_autocmd("BufLeave", {
    group = group,
    callback = function()
      restore_window(api.nvim_get_current_win())
    end,
  })
  api.nvim_create_user_command("AzaleaPlainRead", plain_read, { nargs = "?", complete = "file", bang = true })
end

return M
