-- Loaded only on an explicit review. No disk contents live in the history.
local api, devon = vim.api, require("devon")
local M = {}
local active, comparison
local reasons = {
  changed = "Contents changed",
  conflict = "Local edits",
  deleted = "Path unavailable",
  mode = "Permissions changed",
  time = "Timestamp changed",
  external = "External change",
}

local function warn(text)
  vim.notify(text, vim.log.levels.WARN)
end

local function path(item)
  return vim.fn.strtrans(vim.fn.fnamemodify(item.file, ":~:."))
end

-- Devon clips the end of a cell. Keep both the buffer identity and the
-- filename visible before any shared directory prefix.
local function file_label(item, compact)
  local file = path(item)
  local dir = vim.fn.fnamemodify(file, ":h")
  local label = ("#%d %s"):format(item.buf, vim.fn.fnamemodify(file, ":t"))
  if dir == "." then
    return label
  end
  return compact and label .. "  " .. vim.fn.pathshorten(dir) or label .. "\n" .. dir
end

function M.refresh()
  if not active then
    return
  end
  local rows, items = {}, {}
  for _, item in ipairs(active.entries()) do
    local pending = not item.result
    local id = (pending and "pending:" or "event:") .. item.id
    local status = reasons[item.reason] or reasons.external
    if item.reason == "deleted" and pending then
      status = "Missing on disk"
    end
    items[id] = item
    rows[#rows + 1] = {
      id = id,
      cells = {
        file = { text = (pending and "! " or "  ") .. file_label(item, true), hl = pending and "DevonWarn" or nil },
        status = pending and status or item.result .. " (" .. status .. ")",
        time = item.time,
      },
    }
  end
  active.items = items
  active.list:render(rows)
end

-- A native comparison uses its own tab so existing diff windows are not
-- enlisted. Never discard new panes or a draft when cleaning up that tab.
function M.before_save()
  local c = comparison
  if not c or not api.nvim_tabpage_is_valid(c.tab) or not api.nvim_buf_is_valid(c.disk) then
    comparison = nil
    return true
  end
  local wins = api.nvim_tabpage_list_wins(c.tab)
  if
    #wins > 2
    or #api.nvim_list_tabpages() < 2
    or not vim.tbl_contains(wins, c.right)
    or (#wins == 2 and (not vim.tbl_contains(wins, c.left) or api.nvim_win_get_buf(c.left) ~= c.buf))
    or api.nvim_win_get_buf(c.right) ~= c.disk
    or vim.bo[c.disk].modified
    or (#wins == 2 and vim.bo[c.buf].modified and not vim.tbl_contains({ "", "hide" }, vim.bo[c.buf].bufhidden))
  then
    warn("Close the disk comparison tab first")
    return false
  end
  local ok, err = pcall(vim.cmd, "tabclose " .. api.nvim_tabpage_get_number(c.tab))
  if not ok then
    warn(tostring(err))
    return false
  end
  comparison = nil
  return true
end

local function version(item)
  local stat = vim.uv.fs_stat(item.file)
  if stat and stat.type == "file" and vim.fn.filereadable(item.file) == 1 then
    return { stat.dev, stat.ino, stat.size, stat.mtime, stat.ctime }
  end
end

local function focus_source(s)
  local win = s.origin
  if
    api.nvim_win_is_valid(win)
    and api.nvim_win_get_tabpage(win) == api.nvim_get_current_tabpage()
    and api.nvim_win_get_config(win).relative == ""
    and not vim.wo[win].winfixbuf
    and vim.bo[api.nvim_win_get_buf(win)].buftype == ""
  then
    api.nvim_set_current_win(win)
    return true
  end
end

local function diff(item, s, id)
  if not version(item) then
    return warn("No readable disk file for " .. path(item))
  end
  s.layout:destroy()
  if not M.before_save() then
    return
  end
  local disk = api.nvim_create_buf(false, true)
  local tab
  local ok, err = pcall(function()
    -- Like :DiffOrig, let Neovim handle CRLF and file encodings. Keep the
    -- literal path out of command expansion and avoid file-read hooks.
    api.nvim_buf_call(disk, function()
      vim.cmd.read({
        args = { "++edit " .. item.file },
        magic = { file = false },
        range = { 0 },
        mods = { silent = true, noautocmd = true, keepalt = true },
      })
      api.nvim_buf_set_lines(disk, -2, -1, false, {})
      vim.bo.modified, vim.bo.readonly, vim.bo.modifiable = false, true, false
      vim.bo.bufhidden = "wipe"
    end)
    -- :tab sbuffer can reuse a source window with switchbuf=useopen.
    focus_source(s)
    vim.cmd("tab split")
    tab = api.nvim_get_current_tabpage()
    local left = api.nvim_get_current_win()
    api.nvim_win_set_buf(left, item.buf)
    local right = api.nvim_open_win(disk, true, { win = left, split = "right" })
    comparison = { tab = tab, left = left, right = right, buf = item.buf, disk = disk }
    api.nvim_win_call(left, vim.cmd.diffthis)
    vim.cmd.diffthis()
    vim.wo[right][0].winbar = " Disk (read-only)   q  Back"
    vim.keymap.set("n", "q", function()
      if M.before_save() then
        M.open(s.entries, s.resolve, id)
      end
    end, { buffer = disk, desc = "Return to external changes" })
  end)
  if not ok then
    if api.nvim_buf_is_valid(disk) then
      api.nvim_buf_delete(disk, { force = true })
    end
    if tab and api.nvim_tabpage_is_valid(tab) and #api.nvim_tabpage_list_wins(tab) == 1 then
      pcall(vim.cmd, "tabclose " .. api.nvim_tabpage_get_number(tab))
    end
    warn(tostring(err))
  end
end

local function current(item)
  return api.nvim_buf_is_loaded(item.buf) and api.nvim_buf_get_name(item.buf) == item.file
end

-- Keep native :edit! for encoding detection, undo and the read timestamp
-- used by :write. A failed read can empty the buffer even on E200, and
-- drafts larger than 'undoreload' cannot be recovered with :undo.
local function read_confirmed(item, disk)
  local buf = item.buf
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local opts, modifiable = {}, vim.bo[buf].modifiable
  for _, key in ipairs({ "fileformat", "fileencoding", "bomb", "endofline", "readonly" }) do
    opts[key] = vim.bo[buf][key]
  end
  item.reloading = true
  local ok, err = pcall(api.nvim_buf_call, buf, function()
    vim.cmd.edit({ bang = true, mods = { keepalt = true } })
  end)
  item.reloading = nil
  if not current(item) then
    return warn("The original buffer is no longer open")
  end
  if ok and vim.deep_equal(disk, version(item)) then
    return true
  end
  vim.bo[buf].modifiable, vim.bo[buf].readonly = true, false
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  for key, value in pairs(opts) do
    vim.bo[buf][key] = value
  end
  vim.bo[buf].modified, vim.bo[buf].modifiable = true, modifiable
  vim.cmd.checktime(buf)
  -- :edit! may already have accepted the new timestamp. In that case
  -- Neovim's next :write would skip the usual overwrite confirmation.
  if version(item) then
    vim.bo[buf].readonly = true
    return warn("Reload aborted. Draft kept read-only. Review the new disk version before writing.")
  end
  warn("Reload aborted. Local edits kept. " .. tostring(err or "File changed again."))
end

local function reload(item, s, id)
  local disk = version(item)
  if not disk then
    return warn("No readable disk file for " .. path(item))
  end
  local tick = api.nvim_buf_get_changedtick(item.buf)
  devon.confirm({
    title = "Discard local edits?",
    message = "Reload from disk?\n" .. file_label(item),
    client = "azalea-changes",
    confirm_label = "Reload",
    bind = { widget = s.list, id = id },
  }, function(accepted)
    if not accepted or active ~= s or item.result or not current(item) then
      return
    end
    if tick ~= api.nvim_buf_get_changedtick(item.buf) or not vim.deep_equal(disk, version(item)) then
      vim.cmd.checktime(item.buf)
      return warn("File changed again. Review it before reloading.")
    end
    if read_confirmed(item, disk) and not item.result then
      s.resolve(item.buf, "reloaded")
    end
  end)
end

function M.open(entries, resolve, target)
  if active then
    return active.layout:focus("changes")
  end
  local views = package.loaded["azalea.browser.views"]
  local origin = views and views.source_window() or api.nvim_get_current_win()
  local s = { entries = entries, resolve = resolve, origin = origin }
  s.list = devon.table.new({
    columns = {
      { id = "file", title = "File", min_width = 18, flex = 1 },
      { id = "status", title = "Change", min_width = 11, max_width = 36, priority = 1 },
      { id = "time", title = "Time", width = 8 },
    },
  })
  local function bind(key, desc, action)
    return {
      key = key,
      desc = desc,
      fn = function(ctx)
        local item = s.items[ctx.id]
        if not item then
          return
        end
        if not current(item) then
          return warn("The original buffer is no longer open")
        end
        if not item.result then
          vim.cmd.checktime(item.buf)
        end
        if key ~= "<CR>" and item.result then
          return warn("Select a pending conflict")
        end
        action(item, s, ctx.id)
      end,
    }
  end
  local actions = {
    bind("d", "Diff", diff),
    bind("K", "Keep local", function(item)
      resolve(item.buf, "kept local")
    end),
    bind("r", "Reload", reload),
    bind("<CR>", "Open", function(item)
      s.layout:destroy()
      if focus_source(s) then
        vim.cmd.buffer(item.buf)
      else
        api.nvim_open_win(item.buf, true, { win = -1, split = "below" })
      end
    end),
  }
  s.layout = devon.layout.new({
    client = "azalea-changes",
    title = "External Changes",
    width = { ratio = 0.9, max = 110 },
    height = { ratio = 0.6, max = 22 },
    close_keys = { "q", "<Esc>" },
    panes = { { name = "changes", filetype = "azalea_changes", widget = s.list, actions = actions } },
    on_close = function()
      active = nil
      s.layout:destroy()
    end,
  })
  active = s
  M.refresh()
  -- Devon paints asynchronously. Skip the header on first open and return
  -- to the same pending item after closing the disk comparison.
  local source = s.list:selection_source()
  local stop
  stop = source.observe(function(event)
    if event == "read" and active == s and source.id_at(2) then
      stop()
      s.list:select_by_id(s.items[target] and target or source.id_at(2))
    end
  end)
  if not s.layout:open() then
    active = nil
    s.layout:destroy()
    return warn("Not enough room for external changes")
  end
  s.layout:pane("changes"):set_chrome("right", devon.actions.hints(actions))
end

return M
