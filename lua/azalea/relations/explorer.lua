local api = vim.api
local M = {}

-- Keep one exploration model across jumps, never the popup or pending work.
local active, last
local function note(message)
  vim.notify(message, vim.log.levels.INFO)
end

-- Invalidate the model callback as well as the Devon widget callback. A
-- cancelled branch may already have been reopened when the server replies.
local function cancel(s, branch)
  for key, token in pairs(s.requests) do
    if not branch or key == branch or vim.startswith(key, branch .. "/") then
      s.requests[key] = nil
      if token.cancel then
        token.cancel()
      end
    end
  end
end

local function unwatch(s)
  if s.watcher then
    vim.on_key(nil, s.watcher)
    s.watcher = nil
  end
  if s.autocmd then
    pcall(api.nvim_del_autocmd, s.autocmd)
    s.autocmd = nil
  end
end

local function close(s)
  if active ~= s then
    return
  end
  active = nil
  unwatch(s)
  if s.stop_preview then
    s.stop_preview()
  elseif s.cancel_read then
    s.cancel_read()
  end
  cancel(s)
  if s.view then
    s.view:destroy()
  end
end

local function at_origin(s)
  return s.origin == api.nvim_get_current_win()
    and s.buf == api.nvim_get_current_buf()
    and api.nvim_buf_get_changedtick(s.buf) == s.tick
    and vim.deep_equal(s.cursor, api.nvim_win_get_cursor(0))
end

local function request(s, key, method, params, cb)
  local token = {}
  s.requests[key] = token
  local function reply(err, result)
    if active ~= s or s.dismissed or s.requests[key] ~= token then
      return
    end
    s.requests[key] = nil
    if not s.view and not at_origin(s) then
      return close(s)
    end
    if err then
      note(err.message)
      if not s.view then
        return close(s)
      end
      return cb(nil)
    end
    cb(type(result) == "table" and result or {})
  end
  local sent, id = s.client:request(method, params, reply, s.buf)
  if sent and id then
    token.cancel = function()
      s.client:cancel_request(id)
    end
  elseif not sent then
    reply({ message = "Language server unavailable" })
  end
end

local function calls(model, items, parent)
  local rows = {}
  for i, call in ipairs(items) do
    local item = call.from or call.to or call
    local loc = { uri = item.uri, range = item.selectionRange }
    local recursive, ancestor = false, parent
    while ancestor do
      if vim.deep_equal(loc, ancestor.data) then
        recursive = true
        break
      end
      ancestor = model.nodes[ancestor.id:match("(.+)/")]
    end
    local id = parent and parent.id .. "/" .. i or tostring(i)
    local file = vim.fs.basename(vim.uri_to_fname(loc.uri))
    local label = ("%s%s  %s:%d"):format(item.name, recursive and " (recursive)" or "", file, loc.range.start.line + 1)
    local row =
      { id = id, label = label, data = loc, has_children = not recursive, expanded = not parent and #items == 1 }
    model.nodes[id], model.items[id] = row, item
    rows[i] = row
  end
  return rows
end

local function locations(model, result)
  local groups, by_uri = {}, {}
  model.matches = {}
  for _, item in ipairs(result) do
    local uri = item.uri or item.targetUri
    local range = item.range or item.targetSelectionRange or item.targetRange
    local file = by_uri[uri]
    if not file then
      local id = tostring(#groups + 1)
      file = { id = id, label = vim.fn.fnamemodify(vim.uri_to_fname(uri), ":~:."), has_children = true }
      model.matches[id] = {}
      groups[#groups + 1], by_uri[uri], model.nodes[id] = file, file, file
    end
    local rows = model.matches[file.id]
    -- Location and LocationLink can both point at the same destination.
    local id = ("%s/%d:%d"):format(file.id, range.start.line, range.start.character)
    if not model.nodes[id] then
      local label = ("Line %d, col %d"):format(range.start.line + 1, range.start.character + 1)
      local row = { id = id, label = label, data = { uri = uri, range = range } }
      rows[#rows + 1], model.nodes[id] = row, row
    end
  end
  for _, file in ipairs(groups) do
    file.label = ("%s  (%d)"):format(file.label, #model.matches[file.id])
    file.expanded = #groups == 1
  end
  return groups
end

-- The selected group only contains locations in one file. Reuse the bounded
-- reader because locations_to_items reads entire unopened files on 0.12.
local function quickfix(s, id)
  local selected = s.model.matches[id] or { s.model.nodes[id] }
  if not selected[1] or s.requests.quickfix then
    return
  end
  local uri = selected[1].data.uri
  if not uri:match("^file:") then
    return note("Quickfix needs a file location")
  end
  local path = vim.uri_to_fname(uri)
  local rows = {}
  for i, node in ipairs(selected) do
    rows[i] = node.data.range.start.line + 1
  end
  local token = {}
  s.requests.quickfix = token
  token.cancel = require("azalea.ui.snippet").lines(path, rows, function(lines)
    if active ~= s or s.requests.quickfix ~= token then
      return
    end
    s.requests.quickfix = nil
    local items = {}
    for i, node in ipairs(selected) do
      local line = lines[rows[i]]
      local pos = node.data.range.start
      -- If a line exceeds the preview budget, keep the line jump. UTF-16
      -- units cannot be used as byte columns without the actual source.
      local enc = s.client.offset_encoding
      local col = enc == "utf-8" and pos.character or line and vim.str_byteindex(line, enc, pos.character, false)
      items[i] = {
        filename = path,
        lnum = rows[i],
        col = col and col + 1 or 0,
        text = line or node.label,
        user_data = node.data,
      }
    end
    if vim.fn.setqflist({}, " ", { nr = "$", title = s.model.title, items = items }) ~= 0 then
      return note("Cannot create Quickfix list")
    end
    close(s)
    vim.cmd("botright copen")
  end)
end

-- Only expanded groups read code. One bounded read serves every hit in a
-- file. Cap label enrichment too, even for many hits on the same long line.
local function matches(s, id, done)
  local items = s.model.matches[id]
  local uri = items[1].data.uri
  if not uri:match("^file:") then
    return done(items)
  end
  local rows, token = {}, {}
  for i = 1, math.min(#items, 500) do
    rows[i] = items[i].data.range.start.line + 1
  end
  s.requests[id] = token
  token.cancel = require("azalea.ui.snippet").lines(vim.uri_to_fname(uri), rows, function(lines)
    if active ~= s or s.requests[id] ~= token then
      return
    end
    s.requests[id] = nil
    for i, row in ipairs(rows) do
      if lines[row] then
        local code = vim.fn.strcharpart(vim.trim(lines[row]), 0, 180)
        local item = items[i]
        item.position = item.position or item.label
        item.label = item.position .. "  " .. code
      end
    end
    done(items)
  end)
end

local function show(s)
  unwatch(s)
  s.peek = false
  local model = s.model
  function s.collapse(id)
    cancel(s, id)
  end
  function s.expand(id, done)
    if model.matches then
      return matches(s, id, done)
    end
    local node = model.nodes[id]
    if node.children then
      return done(node.children)
    end
    request(s, id, "callHierarchy/" .. model.direction, { item = model.items[id] }, function(result)
      if result == nil then
        return done(nil)
      end
      node.children = calls(model, result, node)
      node.has_children = #node.children > 0
      if not node.has_children then
        node.expanded = false
      end
      done(node.children)
    end)
  end
  require("azalea.relations.view").tree(s)
end

-- A second press asks to enter the preview, even before LSP has replied.
local function focus_preview(s)
  if not s.peek or s.dismissed then
    return false
  end
  if not at_origin(s) then
    return s.view and s.view:winid() == api.nvim_get_current_win()
  end
  if s.view then
    s.view:focus()
  else
    s.focus_preview = true
  end
  return true
end

function M.open(name, title)
  if active then
    if name == "preview" and focus_preview(active) then
      return
    end
    close(active)
  end
  local resume = name == "resume"
  if resume and not last then
    return note("No call tree to resume")
  end
  local direction = (name == "incomingCalls" or name == "outgoingCalls") and name or nil
  local method = "textDocument/" .. (direction and "prepareCallHierarchy" or name == "preview" and "definition" or name)
  local buf = api.nvim_get_current_buf()
  local client
  if resume then
    client = vim.lsp.get_client_by_id(last.client_id)
  else
    client = vim.lsp.get_clients({ bufnr = buf, method = method })[1]
  end
  if not client then
    return note(resume and "Previous language server stopped" or "No language server supports " .. method)
  end
  local s = {
    origin = api.nvim_get_current_win(),
    buf = buf,
    cursor = api.nvim_win_get_cursor(0),
    tick = api.nvim_buf_get_changedtick(buf),
    requests = {},
    peek = name == "preview",
    client = client,
    model = resume and last or { client_id = client.id, title = title, nodes = {}, items = {}, direction = direction },
  }
  active = s
  function s.close()
    close(s)
  end
  function s.jump(loc)
    close(s)
    if api.nvim_win_is_valid(s.origin) and api.nvim_win_get_buf(s.origin) == buf then
      api.nvim_set_current_win(s.origin)
      vim.lsp.util.show_document(loc, client.offset_encoding, { focus = true })
    end
  end
  if resume then
    return show(s)
  end
  -- A queued reply can run before scheduled cleanup. Invalidate immediately
  -- while leaving window teardown outside key handlers and window transitions.
  function s.dismiss()
    if active == s and not s.dismissed then
      s.dismissed = true
      vim.schedule(s.close)
    end
  end
  -- Observe Escape during lookup and in the non-focused definition preview.
  -- Do not replace the user's mapping in the source buffer.
  s.watcher = vim.on_key(function(key, typed)
    if
      (key == "\27" or typed == "\27")
      and api.nvim_get_current_win() == s.origin
      and api.nvim_get_mode().mode == "n"
    then
      s.dismiss()
    end
  end)
  local params = vim.lsp.util.make_position_params(s.origin, client.offset_encoding)
  if name == "references" then
    params.context = { includeDeclaration = false }
  end
  -- Moving away from the lookup cancels it before an asynchronous reply can
  -- open a stale view. Moving inside a focused preview is deliberately allowed.
  local events = { "CursorMoved", "InsertEnter", "CmdlineEnter", "BufLeave", "WinLeave", "BufWipeout", "LspDetach" }
  s.autocmd = api.nvim_create_autocmd(events, {
    buffer = buf,
    callback = function(ev)
      if ev.event == "LspDetach" then
        if ev.data.client_id == client.id then
          s.close()
        end
        return
      end
      if ev.event ~= "CursorMoved" or not at_origin(s) then
        if not s.view then
          return s.dismiss()
        end
        vim.schedule(function()
          -- BufLeave also runs while focusing our own preview.
          if active == s and not (s.peek and s.view and s.view:winid() == api.nvim_get_current_win()) then
            s.close()
          end
        end)
      end
    end,
  })
  request(s, "root", method, params, function(result)
    if not result or vim.tbl_isempty(result) then
      close(s)
      return note("No results for " .. title)
    end
    if result.uri or result.targetUri then
      result = { result }
    end
    local model = s.model
    if direction then
      model.roots = calls(model, result)
      last = model
    else
      model.roots = locations(model, result)
      local first = model.matches[model.roots[1].id]
      if #model.roots == 1 and #first == 1 then
        if name == "preview" then
          return require("azalea.relations.view").definition(s, first[1].data)
        elseif name == "definition" or name == "implementation" then
          return s.jump(first[1].data)
        end
      end
      if name == "references" or name == "implementation" then
        function s.quickfix(ctx)
          quickfix(s, ctx.id)
        end
      end
    end
    show(s)
  end)
end

return M
