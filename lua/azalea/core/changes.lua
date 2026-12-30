local api = vim.api
local M = {}

-- Keep every unresolved draft independent of the bounded event history. A
-- second change to the same file supersedes the old decision and its ID.
local conflicts, history, missing, serial = {}, {}, {}, 0
local refresh, alert
local function update()
  local view = package.loaded["azalea.core.changes_view"]
  if view and not refresh then
    refresh = true
    vim.schedule(function()
      refresh = nil
      view.refresh()
    end)
  end
end

local function archive(item, result)
  item.result = result
  table.insert(history, 1, item)
  history[101] = nil
  update()
end

local function resolve(buf, result)
  local item = conflicts[buf]
  if item then
    conflicts[buf] = nil
    archive(item, result)
  end
end

local function record(buf, reason)
  serial = serial + 1
  return { id = serial, buf = buf, file = api.nvim_buf_get_name(buf), time = os.date("%H:%M:%S"), reason = reason }
end

local function announce()
  alert = nil
  local count = vim.tbl_count(conflicts)
  if count > 0 then
    local message = (count == 1 and "1 file conflict" or count .. " file conflicts") .. ". Review with <Space>fc."
    if #message > vim.v.echospace then
      message = count .. " conflicts  <Space>fc"
    end
    vim.notify(message, vim.log.levels.WARN)
  end
end

local function before(ev)
  local buf, reason = ev.buf, vim.v.fcs_reason
  -- Neovim can repeat "deleted" on every :checktime while a path is
  -- missing. A subsequent edit, write or reappearance is a new event.
  if reason == "deleted" then
    if missing[buf] == vim.bo[buf].modified then
      return
    end
    missing[buf] = vim.bo[buf].modified
  else
    missing[buf] = nil
  end
  local item = record(buf, reason)
  resolve(buf, "changed again")
  if vim.v.fcs_choice == "" then
    if vim.bo[buf].modified and vim.bo[buf].buftype == "" and vim.g.azalea_provisioned then
      -- Leave fcs_choice empty. The draft stays in memory and Neovim still
      -- checks the original read timestamp before overwriting on :write.
      conflicts[buf] = item
      alert = alert or vim.defer_fn(announce, 80)
      update()
      return
    end
    -- Respect explicit noautoread and retain the native prompt if the UI
    -- hasn't been installed.
    if vim.bo[buf].modified or reason == "changed" then
      vim.v.fcs_choice = "ask"
    end
  end
  archive(item, vim.v.fcs_choice == "" and "buffer kept" or "checked")
end

local function after(ev)
  -- Unmodified buffers with autoread skip FileChangedShell entirely.
  -- v:fcs_reason can still hold an unrelated earlier conflict.
  local auto = vim.bo[ev.buf].autoread
  if (auto or (auto == nil and vim.go.autoread)) and not vim.bo[ev.buf].modified then
    archive(record(ev.buf, "external"), "autoread")
  end
end

local function entries()
  local items = vim.tbl_values(conflicts)
  table.sort(items, function(a, b)
    return a.id > b.id
  end)
  return vim.list_extend(items, history)
end

-- A plain :checktime can skip hidden buffers. Include unsaved drafts when
-- returning to the editor or explicitly reviewing the list.
local function check_drafts()
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and vim.bo[buf].modified and vim.bo[buf].buftype == "" then
      vim.cmd.checktime(buf)
    end
  end
end

local function show()
  check_drafts()
  if not next(conflicts) and not history[1] then
    return vim.notify("No external file changes recorded")
  end
  if not vim.g.azalea_provisioned then
    return vim.notify("Install Azalea plugins to review file changes", vim.log.levels.WARN)
  end
  require("azalea.core.changes_view").open(entries, resolve)
end

function M.before_save()
  local view = package.loaded["azalea.core.changes_view"]
  return not view or view.before_save()
end

local scheduled, all
local function check(ev)
  if ev.event ~= "BufEnter" then
    all = true
  end
  if scheduled or vim.v.vim_did_enter == 0 then
    return
  end
  scheduled = true
  vim.schedule(function()
    local global = all
    scheduled, all = false, false
    if global then
      vim.cmd.checktime()
      check_drafts()
    elseif vim.bo.buftype == "" and api.nvim_buf_get_name(0) ~= "" then
      vim.cmd.checktime(api.nvim_get_current_buf())
    end
  end)
end

function M.setup()
  local group = api.nvim_create_augroup("AzaleaChanges", { clear = true })
  api.nvim_create_autocmd("FileChangedShell", { group = group, callback = before })
  api.nvim_create_autocmd("FileChangedShellPost", { group = group, callback = after })
  local outcomes = { BufWritePost = "saved", BufReadPost = "reloaded", BufFilePost = "renamed" }
  api.nvim_create_autocmd(vim.tbl_keys(outcomes), {
    group = group,
    callback = function(ev)
      -- The review action still has to verify the version after :edit!.
      if ev.event == "BufReadPost" and conflicts[ev.buf] and conflicts[ev.buf].reloading then
        return
      end
      if ev.event ~= "BufWritePost" or not vim.bo[ev.buf].modified then
        missing[ev.buf] = nil
        resolve(ev.buf, outcomes[ev.event])
      end
    end,
  })
  api.nvim_create_autocmd("BufUnload", {
    group = group,
    callback = function(ev)
      missing[ev.buf] = nil
      -- :edit! also emits BufUnload before reading into the same buffer.
      local item = conflicts[ev.buf]
      if item then
        vim.schedule(function()
          if conflicts[ev.buf] == item and not api.nvim_buf_is_loaded(ev.buf) then
            resolve(ev.buf, "closed")
          end
        end)
      end
    end,
  })
  api.nvim_create_autocmd({ "FocusGained", "TermLeave", "BufEnter" }, { group = group, callback = check })
  api.nvim_create_user_command("AzaleaChanges", show, { desc = "Review conflicts and external file changes" })
  vim.keymap.set("n", "<leader>fc", show, { desc = "Review conflicts and external file changes" })
end

return M
