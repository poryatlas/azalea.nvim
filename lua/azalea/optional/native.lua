local M = {}

-- Availability only. Never start an installer, refresh a registry or fetch a
-- binary in response to a startup, health check or ordinary diff request.
function M.probe(name)
  local ok, ffi = pcall(require, "ffi")
  if name == "mason" then
    if
      not ok
      or ffi.os ~= "Linux"
      or not pcall(function()
        ffi.cdef("const char *gnu_get_libc_version(void);")
        return ffi.C.gnu_get_libc_version()
      end)
    then
      return false, "Manual :Mason provisioning requires a Linux glibc host"
    end
  elseif not ok or (ffi.os == "Linux" and not pcall(ffi.load, "libgomp.so.1")) then
    return false, "CodeDiff requires LuaJIT and libgomp.so.1 on Linux"
  end
  return true
end

function M.engine()
  local dir = vim.fn.stdpath("data") .. "/lazy/codediff.nvim/"
  local ext = ({ Darwin = ".dylib", Windows_NT = ".dll" })[vim.uv.os_uname().sysname] or ".so"
  if vim.fn.filereadable(dir .. "libvscode_diff" .. ext) == 1 then
    return true
  end
  local stat = vim.uv.fs_stat(dir .. "VERSION")
  if stat and stat.type == "file" and stat.size < 64 then
    local ok, lines = pcall(vim.fn.readfile, dir .. "VERSION", "", 1)
    local version = ok and lines[1] and lines[1]:match("^%d+%.%d+%.%d+$")
    if version and vim.fn.filereadable(dir .. "libvscode_diff_" .. version .. ext) == 1 then
      return true
    end
  end
  return false, "Build the CodeDiff library or explicitly run :CodeDiff install, then restart"
end

local function unavailable(cmd, reason)
  vim.api.nvim_create_user_command(cmd, function()
    vim.notify(reason, vim.log.levels.WARN)
  end, { nargs = "*", bang = true, range = true })
end

function M.mason()
  local ok, reason = M.probe("mason")
  if not ok then
    return unavailable("Mason", reason)
  end
  require("mason").setup({ PATH = "skip" })
end

function M.codediff()
  local ok, reason = M.probe("codediff")
  if ok then
    ok, reason = pcall(require("azalea.optional.codediff_git"))
  end
  if not ok then
    unavailable("CodeDiff", reason)
    unavailable("VscodeDiff", reason)
    return
  end
  local tools = require("azalea.core.toolchains")
  local ascii = require("azalea.config").options.icon_style == "ascii"
  require("codediff").setup({
    explorer = { icons = ascii and { folder_closed = "+", folder_open = "-" } or nil },
  })
  -- A broken current project must not make CodeDiff retry in an unrelated
  -- cwd. Explicit repository overrides are resolved by the job adapter.
  local function git_error()
    local project, err = tools.project()
    return err or tools.git(project or vim.fn.getcwd()).error
  end
  -- Loading codediff.commands itself requires the engine. Dispatch only
  -- explicit installation requests before loading that module.
  local function run(opts)
    local sub = opts.fargs[1]
    if sub == "install" or sub == "install!" then
      if #opts.fargs ~= 1 then
        return vim.notify("Usage: :CodeDiff install[!]", vim.log.levels.ERROR)
      end
      local installer = require("codediff.core.installer.libvscode_diff")
      local installed, err = installer.install({ force = opts.bang or sub == "install!", silent = false })
      if installed then
        vim.notify("CodeDiff engine installed. Restart Neovim.", vim.log.levels.INFO)
      else
        vim.notify("CodeDiff installation failed: " .. (err or "unknown error"), vim.log.levels.ERROR)
      end
      return
    end
    local found, hint = M.engine()
    if not found then
      return vim.notify(hint, vim.log.levels.WARN)
    end
    if not vim.tbl_contains(opts.fargs, "-C") and not vim.tbl_contains(opts.fargs, "--repo") then
      local reason = git_error()
      if reason then
        return vim.notify(reason, vim.log.levels.WARN)
      end
    end
    local loaded, err = pcall(require, "codediff.core.diff")
    if not loaded then
      return vim.notify("Rebuild the CodeDiff library for this host. " .. tostring(err), vim.log.levels.WARN)
    end
    require("codediff.commands").vscode_diff(opts)
  end
  for _, cmd in ipairs({ "CodeDiff", "VscodeDiff" }) do
    vim.api.nvim_create_user_command(cmd, run, {
      nargs = "*",
      bang = true,
      range = true,
      complete = function(arg, line)
        if not M.engine() or git_error() or not pcall(require, "codediff.core.diff") then
          return line:match("^%s*%S+%s+%S*$") and vim.startswith("install", arg) and { "install" } or {}
        end
        return require("codediff.commands").complete(arg, line)
      end,
    })
  end
end

return M
