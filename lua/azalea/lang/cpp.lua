local M = {}
local tools = require("azalea.core.toolchains")

local function workspace(server)
  return function(buf, start)
    local name = vim.api.nvim_buf_get_name(buf)
    if name == "" or vim.b[buf].azalea_plain_read or vim.bo[buf].buftype ~= "" then
      return
    end
    local project = tools.project(buf)
    local tool = tools.cpp(project)
    if tool.status ~= "ok" then
      vim.notify_once(tool.error, vim.log.levels.WARN)
    elseif tool.name == server then
      local file = vim.uv.fs_realpath(name) or name
      start(project or vim.fs.root(file, vim.lsp.config[server].root_markers) or vim.fs.dirname(file))
    end
  end
end

-- Neovim schedules process creation after root selection. Resolve from the
-- selected workspace at spawn time, never from the then-current buffer.
local function spawn(dispatchers, config)
  local tool = tools.cpp(config.root_dir)
  assert(tool.status == "ok" and config.name == tool.name, tool.error or "C/C++ server binding changed")
  return vim.lsp.rpc.start(vim.list_extend({ tool.path }, tool.args), dispatchers, { cwd = config.root_dir })
end

function M.setup()
  local capabilities = require("blink.cmp").get_lsp_capabilities()
  local servers = { "clangd", "ccls" }
  for _, server in ipairs(servers) do
    vim.lsp.config(server, {
      capabilities = capabilities,
      filetypes = { "c", "cpp" },
      root_dir = workspace(server),
      cmd = spawn,
    })
  end
  -- A queued native start can race :AzaleaPlainRead after FileType.
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("AzaleaCpp", { clear = true }),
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

function M.format(buf)
  local bo = vim.bo[buf]
  if bo.buftype ~= "" or bo.readonly or not bo.modifiable or (bo.filetype ~= "c" and bo.filetype ~= "cpp") then
    return
  end
  if vim.api.nvim_buf_get_name(buf) == "" then
    vim.notify("Save the file before formatting so clang-format can locate its style", vim.log.levels.WARN)
    return
  end
  local tool = tools.resolve("clang_format", { root = tools.project(buf) })
  if tool.status ~= "ok" then
    vim.notify(tool.error, vim.log.levels.WARN)
    return
  end
  require("conform").format({ bufnr = buf, lsp_format = "never", async = false, timeout_ms = 3000 })
end

function M.formatter(buf)
  local tool = tools.resolve("clang_format", { root = tools.project(buf) })
  -- The pinned formatter supplies stdin and literal argv -assume-filename $FILENAME.
  return { command = tool.status == "ok" and tool.path or "" }
end

return M
