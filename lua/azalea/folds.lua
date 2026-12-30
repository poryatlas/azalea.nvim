local api, fn, ts = vim.api, vim.fn, vim.treesitter
local M = {}
local ns = api.nvim_create_namespace("azalea.function-folds")
local views = {}

-- Highlight only the header of a visible fold, using the staged queries.
-- Keep the work bounded even for generated declarations on very long lines.
local function header(row)
  local text = fn.getline(row + 1)
  if #text > 2048 then
    return { { fn.strcharpart(text, 0, 120) } }
  end
  local parser = ts.get_parser(0)
  local tree = parser and parser:trees()[1]
  local query = tree and ts.query.get(parser:lang(), "highlights")
  if not query then
    return { { text } }
  end
  local chunks, col = {}, 0
  for id, node in query:iter_captures(tree:root(), 0, row, row + 1) do
    local first, start, last, stop = node:range()
    if first == row and last == row and start >= col and stop > start then
      if start > col then
        chunks[#chunks + 1] = { text:sub(col + 1, start) }
      end
      chunks[#chunks + 1] = { text:sub(start + 1, stop), "@" .. query.captures[id] .. "." .. parser:lang() }
      col = stop
    end
  end
  if col < #text then
    chunks[#chunks + 1] = { text:sub(col + 1) }
  end
  -- Include wrapped parameters, without reading the function body.
  if not text:find("{", 1, true) then
    local node = ts.get_node({ pos = { row, #(text:match("^%s*")) }, ignore_injections = true })
    while node and node:start() == row do
      if node:type() == "function_definition" then
        local decl = node:field("declarator")[1]
        if decl then
          local last, stop, byte = decl:end_()
          local _, _, start = node:start()
          if last > row and byte - start < 512 then
            local extra = api.nvim_buf_get_text(0, row + 1, 0, last, stop, {})
            chunks[#chunks + 1] = { " " .. vim.trim(table.concat(extra, " "):gsub("%s+", " ")), "Identifier" }
          end
        end
        break
      end
      node = node:parent()
    end
  end
  return chunks
end

function M.text()
  local first, last = vim.v.foldstart, vim.v.foldend
  local chunks = header(first - 1)
  chunks[#chunks + 1] = { ("  ... +%d"):format(last - first), "Comment" }
  return chunks
end

-- Keep native foldlevel and foldexpr intact. Only reverse folds we changed,
-- using extmarks so an insertion above a function doesn't shift the target.
local function remember(view, first, last, closed)
  local id = api.nvim_buf_set_extmark(view.buf, ns, first - 1, 0, { end_row = last, end_col = 0, invalidate = true })
  view[#view + 1] = { id = id, closed = closed }
end

local function close(first, last)
  vim.cmd(("silent! %dfoldclose"):format(first))
  if fn.foldclosed(first) == first and fn.foldclosedend(first) == last then
    return true
  end
  -- The parser may have moved since the fold table was last updated.
  if fn.foldclosed(first) ~= -1 then
    vim.cmd(("silent! %dfoldopen"):format(first))
  end
  return false
end

local function finish(key, restore)
  local view = views[key]
  if not view then
    return
  end
  views[key] = nil
  api.nvim_del_autocmd(view.close)
  api.nvim_del_autocmd(view.unload)
  if not api.nvim_buf_is_loaded(view.buf) then
    return
  end
  -- foldclosed() hides the underlying state while 'zi' is in effect.
  local hidden = restore and not vim.wo.foldenable
  if hidden then
    vim.wo.foldenable = true
  end
  for i = #view, 1, -1 do
    local item = view[i]
    local mark = api.nvim_buf_get_extmark_by_id(view.buf, ns, item.id, { details = true })
    api.nvim_buf_del_extmark(view.buf, ns, item.id)
    if restore and mark[1] and not mark[3].invalid then
      local first, last = mark[1] + 1, mark[3].end_row
      local start = fn.foldclosed(first)
      if item.closed and start == -1 then
        close(first, last)
      elseif not item.closed and start == first and fn.foldclosedend(first) == last then
        vim.cmd(("silent! %dfoldopen"):format(first))
      end
    end
  end
  if hidden then
    vim.wo.foldenable = false
  end
end

local function functions()
  return ts.query.parse(vim.bo.filetype, "(function_definition body: (compound_statement)) @function")
end

local function report(message)
  require("azalea.ui").notify(message, nil, { key = "function-folds", done = true, clear_after_ms = 3000 })
end

local function apply(key, buf, win, tree, ranges)
  local view = { buf = buf }
  local deferred = ranges ~= nil
  local function collapse(first, last)
    if last - first >= vim.wo.foldminlines and first < last then
      local start = fn.foldclosed(first)
      local opened = {}
      while start ~= -1 and start < first do
        local outer_end = fn.foldclosedend(first)
        vim.cmd(("silent! %dfoldopen"):format(first))
        if fn.foldclosed(first) == start then
          break
        end
        opened[#opened + 1] = { start, outer_end }
        start = fn.foldclosed(first)
      end
      if start == -1 and close(first, last) then
        for _, outer in ipairs(opened) do
          remember(view, outer[1], outer[2], true)
        end
        remember(view, first, last, false)
      else
        -- An indent fold can stop early at a label or preprocessor line.
        -- Leave the enclosing class as we found it if the body didn't fit.
        for i = #opened, 1, -1 do
          close(opened[i][1], opened[i][2])
        end
      end
    end
  end
  if deferred then
    for _, range in ipairs(ranges) do
      collapse(range[1], range[2])
    end
  else
    for _, node in functions():iter_captures(tree:root(), buf) do
      local row, _, stop = node:range()
      collapse(row + 1, stop + 1)
    end
  end
  if #view == 0 then
    if deferred then
      return report("No matching folds. Check shiftwidth.")
    end
    return vim.notify("No open multiline function bodies to fold", vim.log.levels.INFO)
  end
  views[key] = view
  local function release()
    finish(key, false)
  end
  view.close = api.nvim_create_autocmd("WinClosed", { pattern = tostring(win), callback = release })
  view.unload = api.nvim_create_autocmd("BufUnload", { buffer = buf, callback = release })
end

-- A single query across a generated translation unit can take seconds.
-- Limit the search to a slice and ignore matches starting in a prior slice.
local function scan(buf, root, valid, done)
  local query, ranges, start = functions(), {}, 0
  local count = api.nvim_buf_line_count(buf)
  local function step()
    if not valid() then
      return
    end
    local limit = math.min(count, start + 2048)
    for _, node in query:iter_captures(root, buf, start, limit) do
      local row = node:start()
      if row >= start and row < limit then
        local body = node:field("body")[1]
        local open, _, stop = body:range()
        if stop > open + 1 then
          local first, last = fn.nextnonblank(open + 2), fn.prevnonblank(stop)
          if first > 0 and first < last and fn.foldlevel(first) > fn.foldlevel(stop + 1) then
            ranges[#ranges + 1] = { first, last }
          end
        end
      end
    end
    start = limit
    if start < count then
      vim.schedule(step)
    else
      done(ranges)
    end
  end
  vim.schedule(step)
end

local pending
local function request(key, buf, win, parser)
  local ui = require("azalea.ui")
  local tick = api.nvim_buf_get_changedtick(buf)
  local watch
  local function cancel()
    if pending == cancel then
      pending = nil
      api.nvim_del_autocmd(watch)
      ui.notify("", nil, { key = "function-folds", done = true, clear_after_ms = 0 })
    end
  end
  pending = cancel
  watch = api.nvim_create_autocmd(
    { "WinLeave", "BufLeave", "BufUnload", "BufReadPre", "FileType", "InsertEnter" },
    { buffer = buf, callback = cancel }
  )
  local function valid()
    if pending ~= cancel then
      return false
    end
    if
      api.nvim_get_current_win() ~= win
      or api.nvim_get_current_buf() ~= buf
      or api.nvim_buf_get_changedtick(buf) ~= tick
      or vim.wo.diff
      or not vim.wo.foldenable
      or vim.wo.foldmethod ~= "indent"
      or not vim.b.azalea_defer_treesitter
    then
      cancel()
      return false
    end
    return true
  end
  ui.notify("Finding functions…", nil, { key = "function-folds" })
  local function parse(pass)
    if not valid() then
      return
    end
    parser:parse(false, function(err, trees)
      if not valid() then
        return
      end
      -- Neovim can resume the partial parse after a redraw timeout.
      if err == "TIMEOUT" and pass < 4 then
        return vim.schedule(function()
          parse(pass + 1)
        end)
      end
      if not (trees and trees[1]) then
        cancel()
        return report("Scan timed out. Use zc to fold.")
      end
      scan(buf, trees[1]:root(), valid, function(ranges)
        cancel()
        apply(key, buf, win, nil, ranges)
      end)
    end)
  end
  parse(1)
end

function M.toggle()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local key = win .. ":" .. buf
  local lang = vim.bo.filetype
  local deferred = vim.b.azalea_defer_treesitter and vim.wo.foldmethod == "indent"
  local supported = (lang == "cpp" or lang == "c")
    and not vim.b.azalea_plain_read
    and not vim.wo.diff
    and (
      deferred
      or ts.highlighter.active[buf]
        and vim.wo.foldmethod == "expr"
        and vim.wo.foldexpr == "v:lua.vim.treesitter.foldexpr()"
    )
  if pending then
    return pending()
  end
  if views[key] then
    return finish(key, supported)
  end
  if not supported or not vim.wo.foldenable then
    vim.notify("Function folds need active C/C++ Tree-sitter folds. Check :checkhealth azalea.", vim.log.levels.INFO)
    return
  end
  local parser = ts.get_parser(buf, lang)
  if not parser then
    return
  end
  if deferred then
    return request(key, buf, win, parser)
  end
  local tree = parser:parse()[1]
  if tree then
    apply(key, buf, win, tree)
  end
end

return M
