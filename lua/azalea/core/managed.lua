local M = {}
local uv = vim.uv
local cache = {}
local host_glibc

local function glibc()
  local ffi = require("ffi")
  ffi.cdef("const char *gnu_get_libc_version(void);")
  return ffi.string(ffi.C.gnu_get_libc_version())
end

-- Keep the digest in memory only. Ignore access time, which hashing itself
-- can update, and invalidate on replacement, content or metadata changes.
local function identity(path)
  local st = uv.fs_stat(path)
  if st and st.type == "file" and uv.fs_access(path, "X") then
    return { st.dev, st.ino, st.size, st.mtime, st.ctime }
  end
end

local function checksum(path, timeout)
  -- Use the system utility directly. An executable named sha256sum from the
  -- user's PATH must not decide which managed artifact is trusted.
  local bin = uv.fs_access("/usr/bin/sha256sum", "X") and "/usr/bin/sha256sum" or "/bin/sha256sum"
  -- SystemObj:wait can wait the entire timeout again after termination.
  -- Keep health's absolute deadline even when a storage device stalls.
  local result
  local child = vim.system({ bin, "--zero", "--", path }, {}, function(out)
    result = out
  end)
  if not vim.wait(timeout, function()
    return result ~= nil
  end, 10, true) then
    if not child:is_closing() then
      child:kill(9)
    end
    return nil
  end
  return result
end

function M.verify(record, deadline)
  if type(record) ~= "table" then
    return nil, "Expected a table with path, platform, glibc and sha256"
  end
  local path = record.path
  if type(path) ~= "string" or path:sub(1, 1) ~= "/" or path:find("\0", 1, true) then
    return nil, "Expected an absolute executable path"
  end
  local host = uv.os_uname()
  local platform = host.sysname .. "-" .. host.machine
  if host.sysname ~= "Linux" or record.platform ~= platform then
    return nil, "Platform mismatch, need a Linux glibc artifact for " .. platform
  end
  if type(record.glibc) ~= "string" or not record.glibc:match("^%d+%.%d+$") then
    return nil, "Expected minimum glibc major.minor"
  end
  if host_glibc == nil then
    local ok, version = pcall(glibc)
    host_glibc = ok and version or false
  end
  if not host_glibc or not vim.version.ge(host_glibc, record.glibc) then
    return nil, "Need glibc >= " .. record.glibc .. ", found " .. (host_glibc or "unknown")
  end
  if type(record.sha256) ~= "string" or #record.sha256 ~= 64 or not record.sha256:match("^%x+$") then
    return nil, "Expected a complete SHA-256 digest"
  end
  local id = identity(path)
  if not id then
    return nil, "Missing or non-executable file " .. path
  end
  local saved = cache[path]
  if not saved or not vim.deep_equal(saved.id, id) then
    if vim.in_fast_event() then
      return nil, "Run :checkhealth azalea to verify " .. path .. " before retrying"
    end
    local timeout = deadline and math.min(2000, math.floor((deadline - uv.hrtime()) / 1e6)) or 2000
    if timeout <= 0 then
      return nil, "SHA-256 verification skipped at deadline"
    end
    local success, result = pcall(checksum, path, timeout)
    if not success or not result or result.code ~= 0 or result.signal ~= 0 then
      return nil, "Check system sha256sum, read access and verification timeout for " .. path
    end
    if not vim.deep_equal(id, identity(path)) then
      return nil, "Artifact changed during verification: " .. path
    end
    saved = { id = id, digest = result.stdout:match("^(%x+) ") }
    cache[path] = saved
  end
  if saved.digest ~= record.sha256:lower() then
    return nil, "SHA-256 mismatch for " .. path
  end
  return path
end

return M
