local M = {}
local tools = require("azalea.core.toolchains")

local function workspace(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or vim.b[buf].azalea_plain_read or vim.bo[buf].buftype ~= "" then
    return
  end
  local project, err = tools.project(buf)
  if err then
    vim.notify_once(err, vim.log.levels.WARN)
    return
  end
  local tool = tools.cpp(project)
  if tool.status ~= "ok" then
    vim.notify_once(tool.error, vim.log.levels.WARN)
    return
  end
  local file = vim.uv.fs_realpath(name) or name
  return tool.name, project or vim.fs.root(file, vim.lsp.config[tool.name].root_markers) or vim.fs.dirname(file)
end

-- Neovim schedules process creation after root selection. Resolve from the
-- selected workspace at spawn time, never from the then-current buffer.
local function spawn(dispatchers, config)
  local tool = tools.cpp(config.root_dir)
  assert(tool.status == "ok" and config.name == tool.name, tool.error or "C/C++ server binding changed")
  return vim.lsp.rpc.start(vim.list_extend({ tool.path }, tool.args), dispatchers, { cwd = config.root_dir })
end

local function detach_stale(buf, name, root)
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, _uninitialized = true })) do
    if client.config.cmd == spawn and (client.name ~= name or client.root_dir ~= root) then
      vim.lsp.buf_detach_client(buf, client.id)
    end
  end
end

local function renamed(ev)
  local buf = ev.buf
  if not vim.api.nvim_buf_is_loaded(buf) then
    return
  end
  local ft = vim.bo[buf].filetype
  if ft ~= "c" and ft ~= "cpp" then
    return
  end
  local server, root = workspace(buf)
  -- A FileType start queued before :file can still have attached the old client.
  detach_stale(buf, server, root)
  if server and vim.lsp.is_enabled(server) then
    local config = vim.deepcopy(vim.lsp.config[server])
    config.root_dir = root
    vim.lsp.start(config, { bufnr = buf, reuse_client = config.reuse_client })
  end
end

function M.setup()
  local capabilities = require("blink.cmp").get_lsp_capabilities()
  local servers = { "clangd", "ccls" }
  for _, server in ipairs(servers) do
    vim.lsp.config(server, {
      capabilities = capabilities,
      filetypes = { "c", "cpp" },
      root_dir = function(buf, start)
        local selected, root = workspace(buf)
        if selected == server then
          start(root)
        end
      end,
      cmd = spawn,
    })
  end
  local group = vim.api.nvim_create_augroup("AzaleaCpp", { clear = true })
  -- didClose must use the old URI. Renaming does not necessarily fire FileType.
  vim.api.nvim_create_autocmd("BufFilePre", {
    group = group,
    callback = function(ev)
      detach_stale(ev.buf)
    end,
  })
  vim.api.nvim_create_autocmd("BufFilePost", { group = group, callback = vim.schedule_wrap(renamed) })
  -- A queued native start can race :AzaleaPlainRead after FileType.
  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(ev)
      local id = ev.data.client_id
      local client = vim.lsp.get_client_by_id(id)
      if client and vim.tbl_contains(servers, client.name) and vim.b[ev.buf].azalea_plain_read then
        vim.schedule(function()
          if
            vim.api.nvim_buf_is_valid(ev.buf)
            and vim.b[ev.buf].azalea_plain_read
            and vim.lsp.buf_is_attached(ev.buf, id)
          then
            vim.lsp.buf_detach_client(ev.buf, id)
          end
        end)
      end
    end,
  })
  vim.lsp.enable(servers)
end

local function formatter(buf)
  local project, err = tools.project(buf)
  if err then
    return { status = "broken", error = err }
  end
  return tools.resolve("clang_format", { root = project })
end

function M.format(buf)
  local bo = vim.bo[buf]
  if bo.buftype ~= "" or bo.readonly or not bo.modifiable or (bo.filetype ~= "c" and bo.filetype ~= "cpp") then
    return
  end
  if vim.api.nvim_buf_get_name(buf) == "" then
    vim.notify("Save the file before formatting so clang-format can locate its style", vim.log.levels.WARN)
    return
  end
  local tool = formatter(buf)
  if tool.status ~= "ok" then
    vim.notify(tool.error, vim.log.levels.WARN)
    return
  end
  require("conform").format({ bufnr = buf, lsp_format = "never", async = false, timeout_ms = 3000 })
end

function M.formatter(buf)
  local tool = formatter(buf)
  -- The pinned formatter supplies stdin and literal argv -assume-filename $FILENAME.
  return { command = tool.status == "ok" and tool.path or "" }
end

return M
