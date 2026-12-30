local api, fn = vim.api, vim.fn
local M = {}
local project_session

local function project_root()
  local views = package.loaded["azalea.browser.views"]
  local origin = views and views.source_window()
  -- A picker can have a different cwd from the file it was opened over.
  if not origin and vim.bo.buftype == "nofile" and api.nvim_win_get_config(0).relative ~= "" then
    local previous = fn.win_getid(fn.winnr("#"))
    if previous ~= 0 and api.nvim_win_is_valid(previous) then
      origin = previous
    end
  end
  local resolve = require("azalea.core.root").resolve
  return origin and api.nvim_win_call(origin, resolve) or resolve()
end

local function base(root)
  return fn.stdpath("state") .. "/azalea/sessions/" .. fn.sha256(root)
end

-- Prefer a manual checkpoint on a timestamp tie (coarse filesystems).
local function latest(root)
  local prefix = base(root)
  local manual, auto = prefix .. ".vim", prefix .. ".auto.vim"
  local function saved(file)
    local stat = vim.uv.fs_stat(file)
    return stat and stat.type == "file" and fn.filereadable(file) == 1 and stat.mtime
  end
  local m, a = saved(manual), saved(auto)
  if a and (not m or a.sec > m.sec or (a.sec == m.sec and a.nsec > m.nsec)) then
    return auto
  end
  return manual
end

local function close_diff()
  return require("azalea.core.changes").before_save()
end

local function window_dir(win)
  return fn.getcwd(win, api.nvim_tabpage_get_number(api.nvim_win_get_tabpage(win)))
end

local function has_project_file(root)
  local resolve = require("azalea.core.root").resolve
  for _, win in ipairs(api.nvim_list_wins()) do
    local buf = api.nvim_win_get_buf(win)
    local path = api.nvim_buf_get_name(buf)
    if
      vim.bo[buf].buftype == ""
      and path ~= ""
      and vim.fs.relpath(root, vim.uv.fs_realpath(path) or path)
      and resolve(buf, window_dir(win)) == root
    then
      return true
    end
  end
end

local function save(auto)
  if not close_diff() then
    return
  end
  local root = project_root()
  if auto and not has_project_file(root) then
    return
  end
  local file = base(root) .. (auto and ".auto.vim" or ".vim")
  local restore = require("azalea.browser").before_save()
  local devon = package.loaded.devon
  if devon then
    local ok, result = pcall(devon.close_all)
    if not ok or result == false then
      if not auto then
        restore()
      end
      vim.notify("Session save cancelled. Devon cleanup failed: " .. tostring(result), vim.log.levels.WARN)
      return
    end
  end
  local options = vim.o.sessionoptions
  local ok, err = pcall(function()
    vim.fn.mkdir(vim.fs.dirname(file), "p", 448)
    -- A project switch uses :lcd. Keep local directories but omit an
    -- unrelated global :cd that would break restore if it disappeared.
    if not vim.fs.relpath(root, fn.getcwd(-1, -1)) then
      vim.opt.sessionoptions:remove("curdir")
    end
    vim.cmd.mksession({ args = { vim.fn.fnameescape(file) }, bang = true })
  end)
  vim.o.sessionoptions = options
  if not auto then
    restore()
  end
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  elseif not auto then
    require("azalea.core.recent").visit(root)
  end
end

local function can_switch(action)
  -- :mksession scripts close windows and change options before :badd can
  -- reject a modified buffer. Check hidden and unnamed drafts as well.
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local opts = vim.bo[buf]
    if opts.modified and (opts.buftype == "" or opts.buftype == "acwrite") then
      local name = vim.fn.strtrans(vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t"))
      local message = ("%s. Save #%d %s first."):format(action, buf, name ~= "" and name or "[No Name]")
      -- Avoid a hit-enter prompt on long filenames or narrow terminals.
      if vim.fn.strdisplaywidth(message) > vim.v.echospace then
        message = ("Save buffer #%d first."):format(buf)
      end
      vim.notify(message, vim.log.levels.WARN)
      return
    end
  end
  return close_diff()
end

-- :mksession writes :args separately. Only retire an unshared argument
-- list that belongs entirely to the project we just left.
local function old_arguments(previous)
  if #api.nvim_list_wins() ~= 1 or fn.argc() == 0 then
    return false
  end
  for _, arg in ipairs(fn.argv()) do
    -- resolve() follows symlinks in the existing prefix even if several
    -- parent directories of a new file still have to be created.
    local path = fn.resolve(fn.fnamemodify(arg, ":p"))
    if not vim.fs.relpath(previous, path) or (vim.fs.root(path, ".git") or previous) ~= previous then
      return false
    end
  end
  return true
end

-- Native session scripts close windows but keep the last project's buffers
-- listed. A subsequent :mksession would then add them to the new project.
-- Only retire old entries after a successful switch. Keep their contents,
-- any visible split and any draft created by a session hook.
local function switching_to(root)
  local previous = project_root()
  if previous == root then
    return function() end
  end
  local buffers = api.nvim_list_bufs()
  return function(opening)
    -- Restored sessions supply their own argument lists.
    if opening and old_arguments(previous) then
      vim.cmd("%argdelete")
    end
    for _, buf in ipairs(buffers) do
      if api.nvim_buf_is_valid(buf) and fn.buflisted(buf) == 1 and #fn.win_findbuf(buf) == 0 then
        local opts, path = vim.bo[buf], api.nvim_buf_get_name(buf)
        if opts.buftype == "" and not opts.modified and path ~= "" then
          local cwd = vim.fs.relpath(root, path) and root or previous
          if require("azalea.core.root").resolve(buf, cwd) ~= root then
            opts.buflisted = false
          end
        end
      end
    end
  end
end

local function source_session(file)
  -- If :source aborts, the cleanup at the end of :mksession never runs.
  local win, loading, session = api.nvim_get_current_win(), vim.g.SessionLoad, vim.v.this_session
  local so, siso = vim.wo[0][0].scrolloff, vim.wo[0][0].sidescrolloff
  local keys = {
    "scrolloff",
    "sidescrolloff",
    "shortmess",
    "splitbelow",
    "splitright",
    "winheight",
    "winwidth",
    "winminheight",
    "winminwidth",
  }
  local globals = {}
  for _, key in ipairs(keys) do
    globals[key] = vim.go[key]
  end
  local ok, err = pcall(vim.cmd.source, fn.fnameescape(file))
  if not ok then
    vim.g.SessionLoad, vim.v.this_session = loading, session
    -- Restore preferred sizes before their minimums.
    for _, key in ipairs(keys) do
      if vim.go[key] ~= globals[key] then
        vim.go[key] = globals[key]
      end
    end
    if api.nvim_win_is_valid(win) then
      vim.wo[win][0].scrolloff, vim.wo[win][0].sidescrolloff = so, siso
    end
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
  return ok
end

local function load(root, manual, quiet)
  local file = manual and base(root) .. ".vim" or latest(root)
  if fn.filereadable(file) ~= 1 then
    if not quiet then
      vim.notify("No saved session for this project", vim.log.levels.INFO)
    end
    return
  end
  if not can_switch("Session not loaded") then
    return
  end
  local finish = switching_to(root)
  require("azalea.browser").close()
  local cwd, global = fn.getcwd(), fn.getcwd(-1, -1)
  if not source_session(file) then
    return
  end
  -- A session without :cd or :lcd would otherwise inherit the previous
  -- project directory and write it back on the next save.
  if fn.isdirectory(root) == 1 then
    for _, win in ipairs(api.nvim_list_wins()) do
      -- nvim_win_call changes the current window without synchronizing
      -- the process cwd. Query the stored directory of the split by ID.
      local dir = window_dir(win)
      if
        api.nvim_win_get_config(win).relative == ""
        and (dir == cwd or dir == global)
        and not vim.fs.relpath(root, dir)
      then
        api.nvim_win_call(win, function()
          vim.cmd.lcd({ args = { root }, magic = { file = false } })
        end)
      end
    end
  end
  finish()
  project_session = true
  require("azalea.core.recent").visit(root)
end

local function open_project(root, restore)
  if fn.isdirectory(root) ~= 1 then
    return vim.notify("Project directory unavailable. Remove it with d.", vim.log.levels.WARN)
  end
  if restore then
    return load(root)
  end
  if not can_switch("Project not opened") then
    return
  end
  local finish = switching_to(root)
  require("azalea.browser").close()
  vim.cmd.enew()
  vim.cmd.lcd({ args = { root }, magic = { file = false } })
  finish(true)
  require("azalea.core.recent").visit(root)
  require("azalea.browser.views").toggle("project", root)
end

function M.setup()
  vim.keymap.set("n", "<leader>ss", function()
    save(false)
  end, { desc = "Save project session" })
  vim.keymap.set("n", "<leader>sl", function()
    load(project_root(), true)
  end, { desc = "Load project session" })
  vim.keymap.set("n", "<leader>fp", function()
    if vim.g.azalea_provisioned == false then
      return vim.notify("Install Azalea plugins to browse recent projects.", vim.log.levels.WARN)
    end
    require("azalea.core.recent").open(open_project)
  end, { desc = "Recent projects" })

  local opts = require("azalea.config").options.sessions
  local group = api.nvim_create_augroup("AzaleaSessions", { clear = true })
  -- Compute intent once. :edit, :args and time spent in a file must never
  -- promote a quick, explicit file visit into a project snapshot.
  local argv = vim.v.argv
  local bare = #argv == 1 or (#argv == 2 and argv[2] == "--embed")
  local directory = fn.argc() == 1 and fn.isdirectory(fn.argv(0)) == 1
  project_session = bare or directory
  local recent = require("azalea.core.recent")
  recent.setup(group, directory and fn.argv(0) or nil)
  if opts.auto_save then
    vim.api.nvim_create_autocmd("VimLeavePre", {
      group = group,
      callback = function()
        if not project_session or vim.v.dying ~= 0 or #api.nvim_list_uis() == 0 then
          return
        end
        save(true)
      end,
    })
  end
  if opts.auto_restore and bare then
    vim.api.nvim_create_autocmd("VimEnter", {
      group = group,
      once = true,
      nested = true,
      callback = function()
        if
          vim.fn.argc() == 0
          and vim.fn.bufname() == ""
          and vim.bo.buftype == ""
          and not vim.bo.modified
          and vim.api.nvim_buf_line_count(0) == 1
          and vim.api.nvim_get_current_line() == ""
          and #vim.api.nvim_list_uis() > 0
        then
          load(project_root(), false, true)
        end
      end,
    })
  end
end

return M
