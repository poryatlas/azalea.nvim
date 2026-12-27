local M = {}
local managed = require("azalea.core.managed")

-- Resolve the longest existing prefix before joining any not-yet-created
-- components. A dangling symlink is not a missing directory we can infer.
local function project(path, file)
  local projects = require("azalea.config").options.projects
  local prefix = path
  while true do
    local real, err, code = vim.uv.fs_realpath(prefix)
    if real then
      local full = vim.fs.joinpath(real, path:sub(#prefix + 1))
      local dir = file and vim.fs.dirname(full) or full
      while not projects[dir] do
        local parent = vim.fs.dirname(dir)
        if parent == dir then
          return
        end
        dir = parent
      end
      return dir
    end
    local parent = vim.fs.dirname(prefix)
    if code ~= "ENOENT" or parent == prefix or vim.uv.fs_lstat(prefix) or vim.fs.basename(prefix) == ".." then
      return nil, err
    end
    prefix = parent
  end
end

function M.project_dir(dir)
  if dir and dir ~= "" then
    return project(vim.fs.abspath(dir), false)
  end
end

function M.project(buf)
  local name = vim.api.nvim_buf_get_name(buf or 0)
  if name ~= "" and vim.bo[buf or 0].buftype == "" then
    return project(name, true)
  end
end

-- A nil root deliberately means host scope, even from a project buffer.
function M.resolve(name, opts)
  local config = require("azalea.config").options
  local record = config.managed[name]
  local result = { name = name, managed_tier = record ~= nil and "overridden" or "unprovisioned" }
  local project = opts and config.projects[opts.root]
  local path = opts and opts.cmd or project and project.toolchains and project.toolchains[name]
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
  elseif record ~= nil then
    local verified, err = managed.verify(record, opts and opts.deadline)
    result.source = "managed"
    if not verified then
      result.status, result.managed_tier = "broken", "rejected"
      result.error = "managed." .. name .. ": " .. err
      return result
    end
    result.path, result.managed_tier = verified, "verified"
  else
    local executable = name == "clang_format" and "clang-format" or name
    path = vim.fn.exepath(executable)
    if path == "" then
      result.status, result.source = "missing", "none"
      result.error = "Install " .. executable .. " or set toolchains." .. name
      return result
    end
    result.path, result.source = path, "host_path"
  end
  result.status = "ok"
  return result
end

function M.cpp(root, deadline)
  local project = require("azalea.config").options.projects[root]
  if project and project.invalid_cpp_lsp then
    return {
      name = "cpp_lsp",
      source = "project",
      managed_tier = "unprovisioned",
      status = "broken",
      error = "Correct the cpp_lsp binding for " .. root,
    }
  end
  local binding = project and project.cpp_lsp
  local tool = M.resolve(
    binding and binding.server or "clangd",
    { root = root, cmd = binding and binding.cmd, deadline = deadline }
  )
  tool.args = binding and binding.args or (tool.name == "ccls" and { "-v=-2" } or {})
  return tool
end

-- Git jobs may outlive the current buffer. Bind from the job directory.
function M.git(dir)
  local root, err = M.project_dir(dir or vim.uv.cwd())
  if err then
    return { name = "git", status = "broken", source = "project", error = err }
  end
  return M.resolve("git", { root = root })
end

function M.fzf_supported(version)
  local major, minor, patch = (version or ""):match("^%s*v?(%d+)%.(%d+)%.(%d+)")
  return patch ~= nil and (tonumber(major) > 0 or tonumber(minor) >= 36)
end

return M
