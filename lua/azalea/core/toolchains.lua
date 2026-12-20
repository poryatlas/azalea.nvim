local M = {}

-- A nil root deliberately means host scope, even from a project buffer.
function M.resolve(name, opts)
  local config = require("azalea.config").options
  local result = { name = name, managed_tier = "not_provisioned_in_v0.1" }
  local project = opts and config.projects[opts.root]
  local path = project and project.toolchains and project.toolchains[name]
  result.source = path and "project" or "toolchains"
  path = path or config.toolchains[name]
  if path then
    -- Let the filesystem traverse ".." after symlinks and reject missing parents.
    if vim.startswith(path, "~/") and vim.env.HOME then
      path = vim.env.HOME .. path:sub(2)
    end
    result.path = path
    -- Both libuv's stat and spawn would silently truncate at an embedded NUL.
    local stat = vim.startswith(path, "/") and not path:find("\0", 1, true) and vim.uv.fs_stat(path)
    if not stat or stat.type ~= "file" or not vim.uv.fs_access(path, "X") then
      result.status = "broken"
      result.error = ("Set an absolute executable path for %s (%s): %s"):format(name, result.source, vim.inspect(path))
      return result
    end
  else
    path = vim.fn.exepath(name)
    if path == "" then
      result.status, result.source = "missing", "none"
      result.error = "Install " .. name .. " or set toolchains." .. name
      return result
    end
    result.path, result.source = path, "host_path"
  end
  result.status = "ok"
  return result
end

function M.fzf_supported(version)
  local major, minor, patch = (version or ""):match("^%s*v?(%d+)%.(%d+)%.(%d+)")
  return patch ~= nil and (tonumber(major) > 0 or tonumber(minor) >= 36)
end

return M
