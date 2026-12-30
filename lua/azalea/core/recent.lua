-- Keep only roots visited by this process in memory. Merge with the on-disk
-- list when opening the picker or quitting, never on the startup path.
local api, fn, uv = vim.api, vim.fn, vim.uv
local M = {}
local visits, limit = {}, 30

function M.visit(root)
  if not root or root == visits[1] then
    return
  end
  for i, path in ipairs(visits) do
    if path == root then
      table.remove(visits, i)
      break
    end
  end
  table.insert(visits, 1, root)
  visits[limit + 1] = nil
end

local function list(write, remove)
  local file = fn.stdpath("state") .. "/azalea/recent.json"
  local roots, seen = {}, {}
  local function add(root)
    if
      #roots < limit
      and type(root) == "string"
      and root:sub(1, 1) == "/"
      and not root:find("%z")
      and not seen[root]
      and root ~= remove
    then
      roots[#roots + 1], seen[root] = root, true
    end
  end
  for _, root in ipairs(visits) do
    add(root)
  end
  if fn.filereadable(file) == 1 then
    local ok, saved = pcall(function()
      return vim.json.decode(fn.readfile(file, "", 1)[1])
    end)
    if ok and type(saved) == "table" then
      for _, root in ipairs(saved) do
        add(root)
      end
    end
  end
  if write then
    local ok, err = pcall(function()
      fn.mkdir(vim.fs.dirname(file), "p", 448)
      local data = vim.json.encode(roots) .. "\n"
      local fd, tmp = assert(uv.fs_mkstemp(file .. ".XXXXXX"))
      local written = uv.fs_write(fd, data, 0)
      uv.fs_close(fd)
      if written ~= #data or not uv.fs_rename(tmp, file) then
        uv.fs_unlink(tmp)
        error("Could not update recent projects")
      end
      visits = {}
    end)
    if not ok then
      vim.notify(tostring(err), vim.log.levels.WARN)
    end
  end
  return roots
end

function M.setup(group, directory)
  api.nvim_create_autocmd({ "VimEnter", "BufReadPost", "BufNewFile" }, {
    group = group,
    callback = function(ev)
      if #api.nvim_list_uis() == 0 or vim.bo[ev.buf].buftype ~= "" then
        return
      end
      if ev.event == "VimEnter" and directory then
        local path = uv.fs_realpath(directory)
        M.visit(path and (vim.fs.root(path, ".git") or path))
      elseif ev.buf == api.nvim_get_current_buf() and (ev.event == "VimEnter" or vim.v.vim_did_enter == 1) then
        M.visit(require("azalea.core.root").resolve(ev.buf))
      end
    end,
  })
  api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      if visits[1] and vim.v.dying == 0 and #api.nvim_list_uis() > 0 then
        list(true)
      end
    end,
  })
end

function M.open(choose)
  require("azalea.ui.projects").open(choose, list(), function(path)
    return list(true, path)
  end)
end

return M
