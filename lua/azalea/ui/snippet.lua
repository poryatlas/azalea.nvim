-- Reading a location must never open the file in the editor or trigger BufRead.
local api, uv = vim.api, vim.uv
local M = {}
local budget, timeout, max_line = 256 * 1024, 150, 4096
local unavailable = "Preview limit reached. Press Enter to open the file."

local function from_buffer(buf, rows)
  local lines, remaining = {}, budget
  local count = api.nvim_buf_line_count(buf)
  for _, row in ipairs(rows) do
    if row <= count and not lines[row] then
      local bytes = api.nvim_buf_get_offset(buf, row) - api.nvim_buf_get_offset(buf, row - 1)
      -- Buffer offsets normally include LF, even for a DOS file. The
      -- final line can omit it. Apply the limit to the content alone.
      if bytes <= max_line + 1 and bytes <= remaining then
        local line = api.nvim_buf_get_lines(buf, row - 1, row, false)[1]
        if #line <= max_line then
          lines[row] = line
          remaining = remaining - bytes
        end
      end
    end
  end
  return lines
end

local function from_disk(fd, size, rows, cancelled, finish)
  local wanted, last = {}, 0
  for _, row in ipairs(rows) do
    wanted[row] = true
    last = math.max(last, row)
  end
  -- LSP gives rows, not offsets. Estimate the first read, then grow only
  -- when necessary. Carry at most one displayable line across reads.
  local lines, row, offset, tail = {}, 1, 0, ""
  local limit = math.min(size, budget)
  local chunk = math.max(4096, last * 48)
  local function consume(_, data)
    if cancelled() then
      return uv.fs_close(fd)
    end
    if not data or data:find("\0", 1, true) then
      uv.fs_close(fd)
      return finish(nil)
    end
    local bytes = #data
    offset = offset + bytes
    data = tail .. data
    local start = 1
    while row <= last do
      local nl = data:find("\n", start, true)
      if not nl and (offset < size or start > #data) then
        break
      end
      local stop = nl or #data + 1
      if wanted[row] then
        local content_end = nl and data:byte(nl - 1) == 13 and stop - 1 or stop
        if content_end - start <= max_line then
          lines[row] = data:sub(start, content_end - 1)
        end
      end
      row, start = row + 1, stop + 1
    end
    if row > last or offset >= limit or bytes == 0 then
      uv.fs_close(fd)
      return finish(lines)
    end
    -- Keep room for CR and one more byte to reject oversized lines.
    tail = data:sub(start, start + max_line + 1)
    chunk = math.min(chunk * 2, limit - offset)
    uv.fs_read(fd, chunk, offset, consume)
  end
  uv.fs_read(fd, math.min(chunk, limit), 0, consume)
end

-- Read a batch of 1-based rows in one pass. Missing or over-budget rows do
-- not prevent navigation. Always deliver outside the libuv callback.
function M.lines(path, rows, done)
  local timer, cancelled
  local function cancel()
    cancelled = true
    if timer and not timer:is_closing() then
      timer:close()
    end
  end
  local function finish(lines, err)
    if not cancelled then
      cancel()
      done(lines or {}, err)
    end
  end
  timer = vim.defer_fn(finish, timeout)
  local buf = vim.fn.bufnr(path)
  if buf > 0 and api.nvim_buf_is_loaded(buf) and api.nvim_buf_get_name(buf) == path then
    vim.schedule(function()
      if not cancelled then
        if api.nvim_buf_is_loaded(buf) and api.nvim_buf_get_name(buf) == path then
          finish(from_buffer(buf, rows))
        else
          finish(nil, "Buffer changed. Retry the preview.")
        end
      end
    end)
    return cancel
  end
  local deliver = vim.schedule_wrap(function(lines)
    finish(lines, not lines and "Cannot read " .. path or nil)
  end)
  uv.fs_stat(path, function(_, stat)
    if cancelled then
      return
    end
    if not stat or stat.type ~= "file" then
      return deliver(nil)
    end
    if stat.size == 0 then
      return deliver({})
    end
    uv.fs_open(path, "r", 0, function(_, fd)
      if not fd then
        return deliver(nil)
      end
      if cancelled then
        return uv.fs_close(fd)
      end
      from_disk(fd, stat.size, rows, function()
        return cancelled
      end, deliver)
    end)
  end)
  return cancel
end

-- Return a contiguous excerpt and a 1-based index within the excerpt.
function M.read(path, row, done)
  local first = math.max(1, row - 5)
  return M.lines(path, vim.fn.range(first, row + 10), function(found, err)
    if not found[row] then
      return done(nil, nil, err or unavailable)
    end
    local start, lines = row, {}
    while found[start - 1] do
      start = start - 1
    end
    while found[start + #lines] do
      lines[#lines + 1] = found[start + #lines]
    end
    done(lines, row - start + 1)
  end)
end

return M
