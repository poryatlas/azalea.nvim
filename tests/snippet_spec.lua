local uv = vim.uv
local snippet = require("azalea.ui.snippet")
local path = vim.fn.tempname()
local read, bytes = uv.fs_read, 0

local function fetch(rows)
  local result, reason
  bytes = 0
  snippet.lines(path, rows, function(lines, err)
    assert(not vim.in_fast_event())
    result, reason = lines, err
  end)
  assert(vim.wait(1000, function()
    return result ~= nil
  end))
  return result, reason
end

local function exercise()
  uv.fs_read = function(fd, size, offset, cb)
    bytes = bytes + size
    return read(fd, size, offset, cb)
  end
  local budget = 256 * 1024
  local function write(lines)
    assert(vim.fn.writefile(lines, path, "b") == 0)
  end
  write({ "one", "", "three", string.rep("x", budget) })
  local lines = fetch({ 3, 1, 3 })
  assert(lines[1] == "one" and lines[3] == "three" and not lines[2])
  assert(bytes > 0 and bytes <= 8192, "early locations should use a small prefix")

  -- CRLF across the first chunk, a maximum-length line, and a long line
  -- spanning multiple reads. Only EOF may terminate a line without LF.
  local first, full = string.rep("x", 4095), string.rep("y", 4096)
  write({ first .. "\r", full, string.rep("z", 40000), "", "end" })
  lines = fetch({ 1, 2, 3, 4, 5, 6 })
  assert(lines[1] == first and lines[2] == full and not lines[3])
  assert(lines[4] == "" and lines[5] == "end" and not lines[6])

  write({ "a", string.rep("x", budget - 6), "split" })
  lines = fetch({ 1, 3 })
  assert(lines[1] == "a" and not lines[3] and bytes == budget)
  assert(vim.fn.bufnr(path) == -1, "preview must not open a buffer")

  -- Cancel after dispatch, before the first read completes.
  local cancel, stale, returned
  bytes = 0
  uv.fs_read = function(fd, size, offset, cb)
    bytes = bytes + size
    return read(fd, size, offset, function(...)
      cancel()
      cb(...)
      returned = true
    end)
  end
  cancel = snippet.lines(path, { 3 }, function()
    stale = true
  end)
  assert(vim.wait(1000, function()
    return returned
  end))
  assert(not stale and bytes <= 8192)

  uv.fs_read = read
  local api = vim.api
  for _, eol in ipairs({ "", "\r" }) do
    write({ first .. eol, full .. eol, full .. "z" .. eol, "end" })
    local disk = fetch({ 1, 2, 3, 4 })
    assert(disk[1] == first and disk[2] == full and not disk[3] and disk[4] == "end")
    local buf = vim.fn.bufadd(path)
    vim.fn.bufload(buf)
    assert(vim.deep_equal(disk, fetch({ 1, 2, 3, 4 })))
    local result
    snippet.lines(path, { 1 }, function(rows)
      result = rows
    end)
    api.nvim_buf_set_name(buf, path .. ".renamed")
    api.nvim_buf_set_lines(buf, 0, 1, false, { "different draft" })
    assert(vim.wait(1000, function()
      return result ~= nil
    end))
    assert(not result[1], "a renamed buffer leaked into the previous file's preview")
    api.nvim_buf_delete(buf, { force = true })
  end
end

local ok, err = xpcall(exercise, debug.traceback)
uv.fs_read = read
vim.fn.delete(path)
assert(ok, err)
