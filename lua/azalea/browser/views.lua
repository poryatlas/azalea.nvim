local api, devon = vim.api, require("devon")
local config = require("azalea.config").options
local options = config.browser
local tabs = {}
local last_outline
local M = {}
local show

local browser_group = api.nvim_create_augroup("AzaleaBrowserTabs", {})
api.nvim_create_autocmd("TabClosed", {
  group = browser_group,
  callback = vim.schedule_wrap(function()
    for id in pairs(tabs) do
      if not api.nvim_tabpage_is_valid(id) then
        tabs[id] = nil
      end
    end
  end),
})
api.nvim_create_autocmd("BufUnload", {
  group = browser_group,
  callback = function(ev)
    if last_outline and ev.buf == last_outline.buf then
      last_outline = nil
    end
  end,
})

local function visible(v)
  return not v.closed and v.layout:winid(v.kind)
end

-- The original split can disappear while a sidebar remains open. Never
-- redirect an edit into another sidebar or a window with 'winfixbuf'.
local function source(v, create)
  if api.nvim_win_is_valid(v.origin) and not vim.wo[v.origin].winfixbuf then
    return v.origin
  end
  for _, win in ipairs(api.nvim_tabpage_list_wins(v.tab.id)) do
    if
      api.nvim_win_get_config(win).relative == ""
      and not vim.wo[win].winfixbuf
      and vim.bo[api.nvim_win_get_buf(win)].buftype == ""
    then
      v.origin = win
      return win
    end
  end
  if create then
    local buf = api.nvim_buf_is_loaded(v.buf) and v.buf or api.nvim_create_buf(true, false)
    v.origin = api.nvim_open_win(buf, false, { split = "right", win = visible(v) })
    return v.origin
  end
end

-- A sidebar has a scratch buffer and may have a different window-local cwd.
function M.source_window()
  local tab = tabs[api.nvim_get_current_tabpage()]
  if tab then
    for _, kind in ipairs({ "project", "outline" }) do
      local v = tab[kind]
      if v and visible(v) == api.nvim_get_current_win() then
        return source(v)
      end
    end
  end
end

local function close(v)
  if v.closed then
    return
  end
  local win = visible(v)
  -- A second layout change may arrive before Devon has painted the restored
  -- row. In that case the new scratch window still points at line one.
  if win and not v.restore then
    v.memory.view = api.nvim_win_call(win, vim.fn.winsaveview)
    v.memory.id = v.pending or v.tree:current_id(win)
  end
  v.closed = true
  v.tab[v.kind] = nil
  if v.group then
    api.nvim_del_augroup_by_id(v.group)
  end
  if v.cancel then
    v.cancel()
  end
  if v.read then
    v.read()
  end
  if v.preview then
    v.preview:destroy()
  end
  v.layout:destroy()
end

function M.close()
  for _, tab in pairs(tabs) do
    for _, kind in ipairs({ "project", "outline" }) do
      if tab[kind] then
        close(tab[kind])
      end
    end
  end
  tabs, last_outline = {}, nil
end

-- Exclude sidebar buffers and splits from :mksession, but put them back
-- in the running editor without stealing focus from the source window.
function M.before_save()
  local pinned, focus = {}, api.nvim_get_current_win()
  for _, tab in pairs(tabs) do
    for _, kind in ipairs({ "project", "outline" }) do
      local v = tab[kind]
      if v then
        if v.pinned and source(v) then
          table.insert(pinned, v)
          v.focused = visible(v) == focus
        end
        close(v)
      end
    end
  end
  local origin = api.nvim_get_current_win()
  return function()
    for _, v in ipairs(pinned) do
      if api.nvim_win_is_valid(v.origin) then
        show(v.tab, v.kind, v.origin, v.path, true, false, "passive")
        if v.focused then
          origin = api.nvim_get_current_win()
        end
      end
    end
    if api.nvim_win_is_valid(origin) then
      api.nvim_set_current_win(origin)
    end
  end
end

-- Deferred paints matter for lazy folders and full follow. A single
-- vim.schedule may run before the desired row exists in the projection.
local function select_row(v)
  local win, memory = visible(v), v.memory
  local id = v.restore and memory.id or v.pending
  if not (win and id) or not v.tree:select_by_id(id, win) then
    return
  end
  if v.restore and memory.view and memory.view.lnum == api.nvim_win_get_cursor(win)[1] then
    api.nvim_win_call(win, function()
      vim.fn.winrestview(memory.view)
    end)
  end
  v.restore, v.pending = false, nil
end

local function expand(v, id, open)
  if not id or not v.tree:get(id) then
    return
  end
  v.current, v.pending = nil, nil
  v.memory.open[id] = open
  if open then
    v.tree:expand(id)
  else
    v.tree:collapse(id)
  end
end

local function observe(v)
  v.tree:selection_source().observe(function(event)
    if event == "read" and not v.closed then
      select_row(v)
    end
  end)
end

local function follow(v)
  if not v.nodes or options.follow == "static" or not api.nvim_win_is_valid(v.origin) then
    return
  end
  local row = api.nvim_win_get_cursor(v.origin)[1]
  -- Symbols are in source order. Only descend the current scope.
  local function find(nodes)
    local lo, hi = 1, #nodes
    while lo <= hi do
      local mid = math.floor((lo + hi) / 2)
      if nodes[mid].data.first <= row then
        lo = mid + 1
      else
        hi = mid - 1
      end
    end
    local node = nodes[hi]
    if not node or node.data.last < row then
      return
    end
    if v.memory.open[node.id] == false then
      if options.follow == "gentle" then
        return node.id
      end
      expand(v, node.id, true)
    end
    return find(node.children) or node.id
  end
  local id = find(v.nodes)
  if id and id ~= v.current then
    v.current, v.pending, v.restore = id, id, false
    select_row(v)
  end
end

local function display_outline(v, selected)
  local nodes = v.symbols
  if not v.memory.full then
    nodes = require("azalea.browser.symbols").filter(nodes, options.kinds[vim.bo[v.buf].filetype])
  end
  if vim.b[v.buf].azalea_largefile then
    -- Do not mutate the reusable provider data in full mode.
    nodes = vim.list_slice(nodes)
    for i, node in ipairs(nodes) do
      if #node.children > 0 then
        local open = v.memory.open[node.id] == true
        nodes[i] = vim.tbl_extend("force", node, { expanded = open })
        v.memory.open[node.id] = open
      end
    end
  end
  v.nodes = nodes
  v.tree:render(nodes)
  for id, open in pairs(v.memory.open) do
    if not open and v.tree:get(id) then
      v.tree:collapse(id)
    end
  end
  if #nodes == 0 then
    local hint = #v.symbols > 0 and "Press a to show all symbols." or "No symbols. Press r to refresh."
    return v.tree:set_state("empty", hint)
  end
  v.tree:set_state("ready")
  if v.restore and not v.tree:get(v.memory.id) then
    v.restore = false
  end
  if selected then
    -- When the current field disappears in compact mode, keep the class.
    v.pending = v.tree:get(selected.id) and selected.id or selected.data.parent
    v.restore, v.current = false, nil
  elseif not v.restore then
    follow(v)
  end
end

local function refresh(v, reason)
  if v.kind == "project" then
    if v.memory.open[v.path] == nil then
      v.memory.open[v.path] = true
    end
    v.generation = (v.generation or 0) + 1
    v.tree:render({
      {
        id = v.path,
        label = vim.fn.strtrans(vim.fs.basename(v.path)) .. "/",
        has_children = true,
        expanded = v.memory.open[v.path] ~= false,
        load_key = tostring(v.generation),
      },
    })
    return
  end
  if v.cancel then
    v.cancel()
    v.cancel = nil
  end
  v.queued = nil
  local win = source(v)
  if win and api.nvim_win_get_buf(win) ~= v.buf then
    v.buf = api.nvim_win_get_buf(win)
    v.memory = { open = {}, key = v.buf }
    v.tab.memory.outline, v.restore = v.memory, false
    -- Devon keeps expansion state by symbol ID across renders. Drop it on
    -- file changes, including files that happen to share the same names.
    local old = v.tree
    v.tree = devon.tree.new()
    v.layout:pane(v.kind):mount(v.tree)
    old:destroy()
    observe(v)
  end
  local buf = v.buf
  v.symbols, v.nodes, v.current, v.pending = nil, nil, nil, nil
  if not api.nvim_buf_is_loaded(buf) then
    return v.tree:set_state("empty", "Source buffer closed")
  end
  local ft = vim.bo[buf].filetype
  local preferred = options.sources[ft]
  local cached = last_outline
  last_outline = nil
  v.tick = api.nvim_buf_get_changedtick(buf)
  v.plain, v.large = vim.b[buf].azalea_plain_read, vim.b[buf].azalea_largefile
  if v.plain then
    return v.tree:set_state("empty", "Plain read mode")
  end
  -- Retain one successful primary Tree-sitter result across layout changes.
  -- Server availability and fallback results can change without an edit.
  if
    reason ~= "force"
    and preferred ~= "lsp"
    and cached
    and cached.buf == buf
    and cached.tick == v.tick
    and cached.ft == ft
  then
    last_outline, v.symbols = cached, cached.nodes
    return display_outline(v)
  end
  if reason == "passive" and v.large then
    return v.tree:set_state("empty", "Large file. Press r")
  end
  v.tree:set_state("loading", "Loading symbols…")
  v.cancel = require("azalea.browser.symbols").read(buf, preferred, function(nodes, source)
    if not visible(v) or v.buf ~= buf then
      return
    end
    if v.tick ~= api.nvim_buf_get_changedtick(buf) or ft ~= vim.bo[buf].filetype then
      return v.tree:set_state("empty", "File changed. Press r to refresh.")
    end
    if preferred ~= "lsp" and source == "treesitter" and #nodes > 0 then
      last_outline = { buf = buf, tick = v.tick, ft = ft, nodes = nodes }
    end
    v.symbols = nodes
    display_outline(v)
  end)
end

local function watch(v)
  local group = api.nvim_create_augroup("AzaleaOutline" .. v.layout:pane(v.kind):bufnr(), {})
  v.group = group
  -- PlainRead sets its flag after :edit returns. Coalesce events and
  -- check the final buffer and reading mode before starting any work.
  local function update()
    local pending = v.queued
    v.queued = nil
    if not pending or not visible(v) or not api.nvim_win_is_valid(v.origin) then
      return
    end
    local buf = api.nvim_win_get_buf(v.origin)
    if
      buf ~= v.buf
      or v.plain ~= vim.b[buf].azalea_plain_read
      or v.large ~= vim.b[buf].azalea_largefile
      or (not v.large and (pending.attached == buf or v.tick ~= api.nvim_buf_get_changedtick(buf)))
    then
      refresh(v, "passive")
    end
  end
  api.nvim_create_autocmd(
    { "BufEnter", "BufWinEnter", "WinEnter", "CursorMoved", "CursorHold", "BufWritePost", "InsertLeave", "LspAttach" },
    {
      group = group,
      callback = function(ev)
        if
          not visible(v)
          or api.nvim_get_current_tabpage() ~= v.tab.id
          or ev.buf ~= api.nvim_get_current_buf()
          or vim.bo.buftype ~= ""
          or api.nvim_win_get_config(0).relative ~= ""
        then
          return
        end
        v.origin = api.nvim_get_current_win()
        if ev.buf == v.buf and (ev.event == "CursorMoved" or ev.event == "WinEnter") then
          follow(v)
          return
        end
        if not v.queued then
          v.queued = {}
          vim.schedule(update)
        end
        if ev.event == "LspAttach" then
          v.queued.attached = ev.buf
        end
      end,
    }
  )
end

local function jump(v, node, oil)
  if not node then
    return
  end
  if v.kind == "outline" and (not api.nvim_buf_is_loaded(v.buf) or v.tick ~= api.nvim_buf_get_changedtick(v.buf)) then
    vim.notify("File changed. Refresh the outline with r.", vim.log.levels.INFO)
    return
  end
  if v.kind == "project" and node.has_children and not oil then
    return expand(v, node.id, v.memory.open[node.id] ~= true)
  end
  source(v, true)
  if not v.pinned then
    close(v)
  end
  api.nvim_set_current_win(v.origin)
  if oil then
    require("oil").open(node.has_children and node.id or vim.fs.dirname(node.id))
  elseif v.kind == "project" then
    local stat = vim.uv.fs_stat(node.id)
    if stat and stat.type == "file" and vim.fn.filereadable(node.id) == 1 then
      vim.cmd.edit({ args = { node.id }, magic = { file = false } })
    else
      vim.notify("Cannot read " .. vim.fn.strtrans(node.id), vim.log.levels.WARN)
    end
  else
    -- A fallback split may still show a different file. The selected row
    -- belongs to the outline's buffer until the queued refresh runs.
    if api.nvim_get_current_buf() ~= v.buf then
      api.nvim_win_set_buf(v.origin, v.buf)
    end
    vim.cmd("normal! m'")
    api.nvim_win_set_cursor(v.origin, { math.min(node.data.row, api.nvim_buf_line_count(v.buf)), node.data.col })
    vim.cmd("normal! zv")
  end
end

local function other(kind)
  return kind == "project" and "outline" or "project"
end

local function actions(v)
  local specs = {}
  local function bind(key, desc, fn)
    table.insert(specs, { key = key, desc = desc, fn = fn })
  end
  bind("q", "Close", function()
    close(v)
  end)
  bind("<Esc>", "Close", function()
    close(v)
  end)
  bind("<CR>", "Open selection", function(ctx)
    jump(v, v.tree:get(ctx.id))
  end)
  bind("l", "Expand", function(ctx)
    expand(v, ctx.id, true)
  end)
  bind("h", "Collapse", function(ctx)
    expand(v, ctx.id, false)
  end)
  bind("r", "Refresh", function()
    refresh(v, "force")
  end)
  bind("P", "Toggle sidebar", function()
    source(v, true)
    close(v)
    show(v.tab, v.kind, v.origin, v.path, not v.pinned)
  end)
  bind("<Tab>", "Switch project / outline", function()
    local next_kind = other(v.kind)
    if v.tab[next_kind] then
      v.tab[next_kind].layout:focus(next_kind)
    else
      source(v, true)
      close(v)
      show(v.tab, next_kind, v.origin, nil, v.pinned)
    end
  end)
  if not v.pinned then
    bind("p", "Toggle preview", function()
      source(v, true)
      close(v)
      show(v.tab, v.kind, v.origin, v.path, false, not v.preview)
    end)
  end
  if v.kind == "outline" then
    bind("a", "Toggle compact / all symbols", function(ctx)
      v.memory.full = not v.memory.full
      if v.symbols and api.nvim_buf_is_loaded(v.buf) then
        display_outline(v, ctx.id and v.tree:get(ctx.id))
      end
    end)
  else
    bind("g/", "Search directory", function(ctx)
      local item = v.tree:get(ctx.id)
      if not item then
        return
      end
      source(v, true)
      local dir = item.has_children and item.id or vim.fs.dirname(item.id)
      if not v.pinned then
        close(v)
      end
      api.nvim_set_current_win(v.origin)
      require("azalea.search").directory(dir, vim.fs.root(v.path, ".git") or v.path)
    end)
  end
  if v.kind == "project" and config.features.oil then
    bind("o", "Edit directory in Oil", function(ctx)
      jump(v, v.tree:get(ctx.id), true)
    end)
  end
  return specs
end

local function preview(v)
  return devon.preview.follow(v.tree:selection_source(), v.layout:pane("preview"), function(id, _, done)
    if v.read then
      v.read()
    end
    local item = v.tree:get(id)
    if not item or item.has_children then
      return { lines = { vim.fn.strtrans(id) } }
    end
    if v.kind == "outline" and not api.nvim_buf_is_loaded(v.buf) then
      return { lines = { "Buffer closed" } }
    end
    local path = v.kind == "project" and id or api.nvim_buf_get_name(v.buf)
    if path == "" then
      return { lines = { "Unnamed buffer" } }
    end
    local row = v.kind == "project" and 1 or item.data.row
    v.read = require("azalea.ui.snippet").read(path, row, function(lines, current, err)
      local doc = { lines = {} }
      local win = v.layout:winid("preview")
      local height = win and api.nvim_win_get_height(win) or 1
      local first = current and math.max(1, current - math.floor(height / 2)) or 1
      lines = lines or { err }
      for i = first, #lines do
        doc.lines[#doc.lines + 1] = devon.text.compile({ { lines[i], i == current and "Search" or nil } })
      end
      done({ doc = doc })
    end)
  end, { debounce_ms = 80, scroll_keys = false })
end

show = function(tab, kind, origin, path, pinned, with_preview, reason)
  if not api.nvim_win_is_valid(origin) then
    return
  end
  local sibling = tab[other(kind)]
  local position = "left"
  api.nvim_set_current_win(origin)
  if sibling and pinned and options.layout == "stacked" and sibling.pinned then
    position = kind == "project" and "above" or "below"
    sibling.layout:focus(sibling.kind)
  elseif sibling and (pinned or not sibling.pinned) then
    close(sibling)
  end
  local buf = api.nvim_win_get_buf(origin)
  if kind == "project" then
    path = path or api.nvim_win_call(origin, function()
      return require("azalea.core.root").resolve(buf)
    end)
  end
  local key = path or buf
  local memory = tab.memory[kind]
  if not memory or memory.key ~= key then
    memory = { key = key, open = {} }
    tab.memory[kind] = memory
  end
  local v = {
    kind = kind,
    path = path,
    tab = tab,
    memory = memory,
    origin = origin,
    buf = buf,
    restore = memory.id ~= nil,
    pinned = pinned,
  }
  tab[kind] = v
  local function load(id, done)
    require("azalea.browser.files").scan(id, v, done)
  end
  v.tree = devon.tree.new({ on_expand = path and load or nil })
  local panes = {
    {
      name = kind,
      title = kind == "project" and "Project" or "Outline",
      filetype = "azalea_" .. kind,
      widget = v.tree,
      actions = actions(v),
    },
  }
  if with_preview then
    panes[2] = { name = "preview", title = "Preview", role = "detail" }
  end
  v.layout = devon.layout.new({
    client = "azalea-browser",
    mode = pinned and "split" or "float",
    breakpoints = { vertical = { cols = 36, lines = 10 } },
    position = position,
    width = pinned and { ratio = 0.3, max = 46 }
      or { ratio = with_preview and 0.9 or 0.6, max = with_preview and 140 or 80 },
    height = { ratio = pinned and 0.5 or 0.75 },
    panes = panes,
    close_keys = false,
    on_close = function()
      close(v)
    end,
  })
  if not v.layout:open() then
    close(v)
    return vim.notify("Not enough room for " .. kind, vim.log.levels.WARN)
  end
  observe(v)
  vim.wo[visible(v)].cursorline = true
  if with_preview then
    v.preview = preview(v)
  end
  refresh(v, reason)
  if pinned and kind == "outline" then
    watch(v)
  end
end

function M.toggle(kind, path)
  if not (devon.has("tree.on_expand") and devon.has("preview.follow")) then
    return vim.notify("Update devon.nvim for project and outline views", vim.log.levels.WARN)
  end
  local id = api.nvim_get_current_tabpage()
  local tab = tabs[id] or { id = id, memory = {} }
  tabs[id] = tab
  if tab[kind] then
    close(tab[kind])
    return
  end
  local origin = api.nvim_get_current_win()
  local sibling = tab[other(kind)]
  if sibling and visible(sibling) == origin then
    origin = source(sibling, true)
  end
  show(tab, kind, origin, path)
end

return M
