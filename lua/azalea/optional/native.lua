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
  if not ok then
    unavailable("CodeDiff", reason)
    unavailable("VscodeDiff", reason)
    return
  end
  local ascii = require("azalea.config").options.icon_style == "ascii"
  require("codediff").setup({
    explorer = { icons = ascii and { folder_closed = "+", folder_open = "-" } or nil },
  })
  -- Leave the plugin's range, bang and command completion intact. The
  -- engine is optional and only an explicit install may acquire it.
  local function run(opts)
    if opts.fargs[1] ~= "install" and opts.fargs[1] ~= "install!" then
      local found, hint = M.engine()
      if not found then
        vim.notify(hint, vim.log.levels.WARN)
        return
      end
      local loaded, err = pcall(require, "codediff.core.diff")
      if not loaded then
        vim.notify("Rebuild the CodeDiff library for this host. " .. tostring(err), vim.log.levels.WARN)
        return
      end
    end
    require("codediff.commands").vscode_diff(opts)
  end
  for _, cmd in ipairs({ "CodeDiff", "VscodeDiff" }) do
    vim.api.nvim_create_user_command(cmd, run, {
      nargs = "*",
      bang = true,
      range = true,
      complete = function(arg, line)
        return require("codediff.commands").complete(arg, line)
      end,
    })
  end
end

return M
