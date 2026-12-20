-- The same client can run against a bare Devon checkout or a configured host.
local devon = require("devon")
assert((devon.api_level or 0) >= 1, "Upgrade devon.nvim to API level 1")
for _, feature in ipairs({ "layout", "tree", "table", "log", "prompt", "confirm", "actions", "status", "buf" }) do
  assert(devon.has(feature), "Upgrade devon.nvim for " .. feature)
end

local M = {}
local api = vim.api
local function nodes(reverse)
  local linux = { id = "linux", label = "Linux" }
  local mac = { id = "mac", label = "macOS" }
  return { { id = "builds", label = "Builds", children = reverse and { mac, linux } or { linux, mac } } }
end

local function row(id, name, state)
  return { id = id, cells = { name = name, state = { text = state, hl = "DevonOk" } } }
end

function M.open()
  local c = {
    tree = devon.tree.new(),
    table = devon.table.new({
      columns = {
        { id = "name", title = "Target", min_width = 15, flex = 1 },
        { id = "state", title = "State", min_width = 12 },
      },
    }),
    log = devon.log.new({ client = "builds", max_lines = 20, flush_ms = 0 }),
    windows = {},
    rebinds = {},
    rows = { row("linux", "Linux", "构建"), row("mac", "macOS", "ready") },
  }
  local actions = {
    {
      key = "zI",
      desc = "Inspect target",
      fn = function(ctx)
        c.inspected = ctx.id
      end,
    },
  }
  c.layout = devon.layout.new({
    mode = "float",
    client = "builds",
    title = "Builds",
    width = { ratio = 1, max = 140 },
    panes = {
      { name = "tree", widget = c.tree },
      { name = "detail", role = "detail", widget = c.table, actions = actions },
    },
    on_pane_rebind = function(name, winid)
      c.windows[name] = winid
      c.rebinds[#c.rebinds + 1] = { name = name, winid = winid }
    end,
  })
  c.tree:render(nodes(false))
  c.table:render(c.rows)
  assert(c.layout:open())
  c.tree:expand("builds")
  local detail = c.layout:pane("detail")
  detail:set_chrome("right", devon.actions.hints(actions))
  function c:show_log()
    detail:mount(self.log)
  end
  function c:show_table()
    detail:mount(self.table)
  end
  function c:filter(done)
    local function apply(text)
      local filtered = vim.tbl_filter(function(item)
        return item.cells.name:lower():find(text:lower(), 1, true) ~= nil
      end, self.rows)
      self.table:render(filtered)
    end
    return devon.prompt({ title = "Filter", client = "builds", pane = detail, on_change = apply }, function(value)
      apply(value or "")
      done(value)
    end)
  end
  function c:confirm(id, done)
    return devon.confirm(
      { title = "Publish " .. id .. "?", client = "builds", bind = { widget = self.table, id = id } },
      done
    )
  end
  function c:destroy()
    self.layout:destroy()
    self.log:destroy()
    self.table:destroy()
  end
  return c
end

local function wait(condition)
  assert(vim.wait(1500, condition, 1), "console did not repaint")
end

local function resize(cols, lines)
  vim.o.columns, vim.o.lines = cols, lines
  api.nvim_exec_autocmds("VimResized", {})
end

local function text(buf, lnum)
  return api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1] or ""
end

local function check_cells(c, buf)
  for _, value in ipairs({ "ready", "构建", "é", "🙂" }) do
    c.table:update_cell("linux", "state", { text = value, hl = "DevonOk" })
    wait(function()
      return text(buf, 3):find(value, 1, true)
    end)
    local first, last = text(buf, 3):find(value, 1, true)
    local found = false
    for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
      if mark[2] == 2 and mark[4].hl_group == "DevonOk" then
        assert(mark[3] == first - 1 and mark[4].end_col == last)
        found = true
      end
    end
    assert(found, "no cell highlight for " .. value)
  end
end

local function check_keys(buf)
  assert(vim.fn.maparg("g?", "n") ~= "" and vim.fn.maparg("?", "n") == "")
  local count = #api.nvim_list_wins()
  api.nvim_feedkeys("g?", "mx", false)
  wait(function()
    return #api.nvim_list_wins() == count + 1
  end)
  api.nvim_feedkeys("q", "mx", false)
  wait(function()
    return api.nvim_get_current_buf() == buf
  end)
  vim.cmd("silent normal! gg/Linux\r")
  assert(vim.fn.line(".") == 3)
  vim.cmd("normal! yy")
  assert(vim.fn.getreg('"') == text(buf, 3) .. "\n")
  -- Capture an explicit register copy without consulting a machine clipboard.
  local saved, copied = vim.g.clipboard, nil
  local function copy(lines)
    copied = lines[1]
  end
  local function paste()
    return { {}, "v" }
  end
  vim.g.clipboard = { name = "test", copy = { ["+"] = copy, ["*"] = copy }, paste = { ["+"] = paste, ["*"] = paste } }
  vim.fn["provider#clipboard#Executable"]()
  vim.cmd('normal! "+yy')
  assert(copied == text(buf, 3))
  vim.g.clipboard = saved
  if saved then
    vim.fn["provider#clipboard#Executable"]()
  end
  devon.yank("Linux")
  assert(vim.fn.getreg('"') == "Linux")
end

local function benchmark(c, buf)
  local samples = {}
  for round = 1, 20 do
    local rows = {}
    for n = 1, 500 do
      rows[n] = row(tostring(n), "目标 " .. n, "完成 " .. round)
    end
    local start = vim.uv.hrtime()
    c.table:render(rows)
    wait(function()
      return text(buf, 501):match("完成 " .. round .. "$")
    end)
    samples[round] = (vim.uv.hrtime() - start) / 1e6
    assert(c.table:selection_source().id_at(501) == "500")
  end
  table.sort(samples)
  local stats = { median_ms = (samples[10] + samples[11]) / 2, p95_ms = samples[19] }
  io.stdout:write(("Devon 500 rows × 2 columns, median %.2f ms, p95 %.2f ms\n"):format(stats.median_ms, stats.p95_ms))
  return stats
end

-- A host can exercise its own adapters while this portable client is busy.
function M.selftest(while_compiling)
  local cols, lines = vim.o.columns, vim.o.lines
  resize(128, 36)
  local handlers = #api.nvim_get_autocmds({ event = "VimResized" })
  local c = M.open()
  local tree, detail = c.layout:pane("tree"), c.layout:pane("detail")
  local left, right = tree:bufnr(), detail:bufnr()
  wait(function()
    return c.tree:selection_source().id_at(2) == "linux"
  end)
  assert(tree:focus() and c.tree:select_by_id("linux"))
  c.tree:render(nodes(true))
  wait(function()
    return c.tree:selection_source().id_at(3) == "linux"
  end)
  assert(c.tree:current_id() == "linux")
  resize(40, 11)
  wait(function()
    return c.layout:orientation() == "single" and not c.windows.detail
  end)
  resize(128, 36)
  wait(function()
    return c.layout:orientation() == "horizontal"
      and c.windows.detail
      and c.windows.detail == detail:winid()
      and c.tree:selection_source().id_at(3) == "linux"
  end)
  assert(c.tree:current_id(tree:winid()) == "linux" and #c.rebinds >= 4)
  assert(detail:focus() and c.table:select_by_id("linux"))
  c.table:render({ c.rows[2], c.rows[1] })
  wait(function()
    return c.table:selection_source().id_at(3) == "linux"
  end)
  api.nvim_feedkeys("zI", "mx", false)
  assert(c.inspected == "linux" and c.table:current_id() == "linux")
  check_cells(c, right)
  check_keys(right)

  local cancelled, declined = 0, 0
  c:filter(function(value)
    assert(value == nil)
    cancelled = cancelled + 1
  end):cancel()
  c:confirm("linux", function(ok)
    assert(ok == false)
    declined = declined + 1
  end):cancel()
  wait(function()
    return cancelled == 1 and declined == 1
  end)
  c:show_log()
  for n = 1, 35 do
    c.log:append("record " .. n .. "\n")
  end
  wait(function()
    return text(right, 20) == "record 35"
  end)
  assert(api.nvim_buf_line_count(right) == 20 and text(right, 1) == "record 16")
  c:show_table()
  local stats = benchmark(c, right)
  devon.notify("Compiling", vim.log.levels.INFO, { key = "builds:compile" })
  assert(devon.status():find("Compiling", 1, true))
  if while_compiling then
    while_compiling(c)
  end
  devon.notify("Ready", vim.log.levels.INFO, { key = "builds:compile", done = true, clear_after_ms = 0 })
  c:destroy()
  assert(not api.nvim_buf_is_valid(left) and not api.nvim_buf_is_valid(right))
  local code = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(code, 0, -1, false, { "keep" })
  local preview = devon.layout.new({
    mode = "float",
    panes = { { name = "source", role = "code", bufnr = code, attachment = "borrowed_readonly" } },
  })
  assert(preview:open())
  preview:destroy()
  assert(api.nvim_buf_is_valid(code) and text(code, 1) == "keep" and vim.bo[code].modifiable)
  api.nvim_buf_delete(code, { force = true })
  wait(function()
    return #api.nvim_get_autocmds({ event = "VimResized" }) == handlers
  end)
  resize(cols, lines)
  return stats
end

return M
