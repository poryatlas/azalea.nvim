local api = vim.api
local devon = require("devon")
local snippet = require("azalea.ui.snippet")
local ns = api.nvim_create_namespace("AzaleaDefinitionPreview")
local M = {}

local function preview(s, loc, done)
  if s.cancel_read then
    s.cancel_read()
  end
  if not loc or not loc.uri:match("^file:") then
    return done({ lines = { { text = "Select a file location" } } }, 1)
  end
  local row = loc.range.start.line + 1
  s.cancel_read = snippet.read(vim.uri_to_fname(loc.uri), row, function(lines, current, err)
    local doc = { lines = {} }
    for i, line in ipairs(lines or { err }) do
      doc.lines[i] = devon.text.compile({ { line, i == current and "Search" or nil } })
    end
    done(doc, current or 1)
  end)
end

function M.definition(s, loc)
  if not devon.has("win") then
    s.close()
    return vim.notify("Update devon.nvim to enable definition preview", vim.log.levels.WARN)
  end
  local title = ("%s:%d"):format(vim.fs.basename(vim.uri_to_fname(loc.uri)), loc.range.start.line + 1)
  local popup = devon.popup({
    title = title,
    relative = "cursor",
    role = "detail",
    enter = false,
    client = "azalea-relations",
    filetype = "azalea_definition",
    width = { ratio = 0.8, max = 100 },
    height = { ratio = 0.6, max = 16 },
    on_close = s.close,
  })
  s.view = popup
  local win = popup:open()
  if not win then
    return s.close()
  end
  local buf = popup:bufnr()
  api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = s.dismiss })
  local function draw(doc, row)
    if s.dismissed or not popup:is_open() then
      return
    end
    local grant = devon.buf.attach(buf, "owned_display", { ns = ns })
    local ok, err = pcall(devon.render.apply, buf, ns, doc)
    devon.buf.detach(buf, grant)
    if ok then
      api.nvim_win_set_cursor(win, { row, 0 })
    else
      s.close()
      vim.notify(tostring(err), vim.log.levels.WARN)
    end
  end
  draw({ lines = { { text = "Loading definition…" } } }, 1)
  preview(s, loc, draw)
  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, s.close, { buffer = buf, desc = "Close preview" })
  end
  vim.keymap.set("n", "<CR>", function()
    s.jump(loc)
  end, { buffer = buf, desc = "Jump to definition" })
  if s.focus_preview then
    popup:focus()
  end
end

function M.tree(s)
  if not (devon.has("tree.on_expand") and devon.has("layout.toggle_zoom") and devon.has("preview.follow")) then
    s.close()
    return vim.notify("Update devon.nvim to enable relationship views", vim.log.levels.WARN)
  end
  local model, selected = s.model, s.model.selected
  local tree
  tree = devon.tree.new({
    on_expand = s.expand,
    on_cursor = function(id)
      -- Devon commits its projection asynchronously. A row can be selected
      -- by ID only after the first paint, not when opening the layout.
      if selected and id then
        local target = selected
        selected = nil
        if tree:select_by_id(target) then
          return
        end
      end
      model.selected = id or model.selected
    end,
  })
  local function expand(ctx)
    local node = model.nodes[ctx.id]
    if node and (node.has_children or node.children and #node.children > 0) then
      node.expanded = true
      tree:expand(ctx.id)
    end
  end
  local function collapse(ctx)
    local node = model.nodes[ctx.id]
    if not node then
      return
    end
    if node.expanded then
      node.expanded = false
      if s.collapse then
        s.collapse(ctx.id)
      end
      tree:collapse(ctx.id)
    else
      local parent = ctx.id:match("(.+)/")
      if parent then
        tree:select_by_id(parent)
      end
    end
  end
  local function jump(ctx)
    local node = model.nodes[ctx.id]
    if node and node.data then
      model.selected = node.id
      s.jump(node.data)
    elseif node then
      if node.expanded then
        collapse(ctx)
      else
        expand(ctx)
      end
    end
  end
  local follow
  function s.stop_preview()
    if follow then
      follow:destroy()
      follow = nil
    end
    if s.cancel_read then
      s.cancel_read()
      s.cancel_read = nil
    end
  end
  local function toggle()
    local layout = s.view
    if not layout:toggle_zoom("tree") then
      return
    end
    if follow then
      return s.stop_preview()
    end
    if not layout:winid("snippet") then
      layout:toggle_zoom("tree")
      return vim.notify("Not enough room for a preview", vim.log.levels.INFO)
    end
    follow = devon.preview.follow(tree:selection_source(), layout:pane("snippet"), function(id, _, done)
      preview(s, model.nodes[id].data, function(doc, row)
        local win = layout:winid("snippet")
        if win then
          local first = math.max(1, row - math.floor(api.nvim_win_get_height(win) / 2))
          doc.lines = vim.list_slice(doc.lines, first)
        end
        done({ doc = doc, filetype = "azalea_snippet" })
      end)
    end, { debounce_ms = 80 })
  end
  local actions = {
    { key = "l", desc = "Expand", fn = expand },
    { key = "h", desc = "Collapse or parent", fn = collapse },
    { key = "p", desc = "Toggle preview", fn = toggle },
    { key = "<CR>", desc = "Open", fn = jump },
  }
  if s.quickfix then
    actions[#actions + 1] = { key = "<M-q>", desc = "Send file or location to Quickfix", fn = s.quickfix }
  end
  local layout = devon.layout.new({
    client = "azalea-relations",
    title = model.title,
    close_keys = { "q", "<Esc>" },
    on_close = s.close,
    width = { ratio = 0.85, max = 145 },
    height = { ratio = 0.75, max = 42 },
    breakpoints = { vertical = { cols = 30, lines = 12 } },
    panes = {
      { name = "tree", widget = tree, actions = actions, filetype = "azalea_relations" },
      { name = "snippet", role = "detail", filetype = "azalea_snippet" },
    },
  })
  s.view = layout
  tree:render(model.roots)
  if not layout:open() then
    return s.close()
  end
  layout:toggle_zoom("tree")
end

-- A separate, disposable picker. It does not overwrite the last call tree.
function M.files(paths, on_select)
  local model = { title = "Switch source and header", roots = {}, nodes = {} }
  for i, path in ipairs(paths) do
    local pos = { line = 0, character = 0 }
    local loc = { uri = vim.uri_from_fname(path), range = { start = pos, ["end"] = pos } }
    local node = { id = tostring(i), label = vim.fn.fnamemodify(path, ":~:."), data = loc }
    model.roots[i], model.nodes[node.id] = node, node
  end
  local s = { model = model }
  function s.close()
    if s.stop_preview then
      s.stop_preview()
    end
    if s.view then
      local view = s.view
      s.view = nil
      view:destroy()
    end
  end
  function s.jump(loc)
    s.close()
    on_select(vim.uri_to_fname(loc.uri))
  end
  M.tree(s)
end

return M
