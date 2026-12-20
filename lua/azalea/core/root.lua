local M = {}

local function canonical(path)
  return vim.uv.fs_realpath(path) or vim.fs.normalize(vim.fs.abspath(path), { expand_env = false })
end

local function workspace(bufnr, path)
  local best
  local function consider(dir)
    if type(dir) == "string" and dir ~= "" then
      dir = canonical(dir)
      if (not best or #dir > #best) and vim.fs.relpath(dir, path) then
        best = dir
      end
    end
  end

  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
    if not client.workspace_folders or #client.workspace_folders == 0 then
      consider(client.root_dir or (client.config and client.config.root_dir))
    else
      for _, folder in ipairs(client.workspace_folders) do
        if folder.uri and vim.startswith(folder.uri, "file:") then
          consider(vim.uri_to_fname(folder.uri))
        end
      end
    end
  end
  return best
end

---Pass the original window's cwd when resolving after a context switch.
---@param bufnr? integer
---@param cwd? string
---@return string
function M.resolve(bufnr, cwd)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(bufnr)
  local path
  if vim.bo[bufnr].buftype == "" then
    if name == "" then
      path = canonical(cwd or vim.fn.getcwd())
    else
      -- Resolve the parent for a new file whose own realpath does not exist yet.
      path = vim.uv.fs_realpath(name) or vim.fs.joinpath(canonical(vim.fs.dirname(name)), vim.fs.basename(name))
    end
  elseif vim.bo[bufnr].filetype == "oil" and package.loaded.oil then
    local dir = package.loaded.oil.get_current_dir(bufnr)
    path = dir and canonical(dir)
  end
  if path then
    local git = vim.fs.root(path, ".git")
    if git then
      return canonical(git)
    end
    local dir = workspace(bufnr, path)
    if dir then
      return dir
    end
  end
  return canonical(cwd or vim.fn.getcwd())
end

function M.setup()
  vim.api.nvim_create_user_command("AzaleaRoot", function()
    vim.api.nvim_echo({ { M.resolve() } }, false, {})
  end, { desc = "Show the project root for this buffer" })
end

return M
