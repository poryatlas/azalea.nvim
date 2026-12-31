local M = {
  REQUIRED_DEVON_API_LEVEL = 1,
  REQUIRED_DEVON_FEATURES = { "layout", "tree", "table", "log", "prompt", "confirm", "actions", "status", "buf" },
  initialized = false,
  register_ui_input = true,
  register_ui_select = true,
}

function M.check_devon(devon)
  if devon == nil then
    local ok, module = pcall(require, "devon")
    if not ok then
      return false, "Cannot load devon.nvim. Run sh install.sh --install. " .. tostring(module)
    end
    devon = module
  end
  local level = type(devon) == "table" and devon.api_level
  if type(level) ~= "number" or level < M.REQUIRED_DEVON_API_LEVEL then
    return false, "Upgrade devon.nvim to api_level >= " .. M.REQUIRED_DEVON_API_LEVEL
  end
  for _, feature in ipairs(M.REQUIRED_DEVON_FEATURES) do
    local ok, available = pcall(devon.has, feature)
    if not ok or available ~= true then
      return false, "Upgrade devon.nvim to provide " .. feature
    end
  end
  return true
end

function M.notify(text, level, opts)
  return require("devon").notify(text, level, opts)
end

function M.status(opts)
  return require("devon").status(opts)
end

function M.status_segment(max_width)
  return M.initialized
      and M.status({
        escape_statusline = true,
        max_width = type(max_width) == "number" and max_width or nil,
      })
    or ""
end

local function register_select()
  local opts = { no_hide = true }
  require("fzf-lua").register_ui_select(opts)
  local select = vim.ui.select
  -- Resolve before fzf-lua can move focus or choose its PATH fallback.
  vim.ui.select = function(items, options, done)
    local root = require("azalea.core.root").resolve()
    local tool = require("azalea.core.toolchains").resolve("fzf", { root = root })
    if tool.status ~= "ok" then
      vim.notify(tool.error, vim.log.levels.ERROR)
      return done(nil, nil)
    end
    opts.fzf_bin = tool.path
    -- The provider creates a window synchronously on success, but returns
    -- without calling the consumer if e.g. the fzf version check fails.
    local opened = false
    opts.winopts = {
      on_create = function()
        opened = true
      end,
    }
    local function finish(_, idx)
      if done then
        local deliver = done
        done = nil
        -- The provider maps a selected boolean false to nil. Keep its index.
        return deliver(idx and items[idx], idx)
      end
    end
    -- The pinned code-action preset probes a second, unbound fzf before
    -- applying host options. Use the generic list with the caller's formatter.
    if options and options.kind == "codeaction" then
      options = vim.tbl_extend("force", {}, options)
      options.kind = nil
    end
    select(items, options or {}, finish)
    if not opened then
      finish(nil, nil)
    end
  end
  return vim.ui.select
end

local function register_progress()
  local group = vim.api.nvim_create_augroup("AzaleaProgress", { clear = true })
  local active = {}
  local function finish(key)
    active[key] = nil
    M.notify("", nil, { key = key, done = true, clear_after_ms = 0 })
  end
  vim.api.nvim_create_autocmd("LspProgress", {
    group = group,
    pattern = { "begin", "report", "end" },
    callback = function(ev)
      local id, params = ev.data.client_id, ev.data.params
      local value = params.value
      local key = ("lsp:%d:%s:%s"):format(id, type(params.token), params.token)
      if value.kind == "end" then
        return finish(key)
      end
      active[key] = id
      local message = value.message or value.title or "LSP"
      if value.percentage then
        message = ("%s %d%%"):format(message, value.percentage)
      end
      M.notify(message, nil, { key = key })
    end,
  })
  vim.api.nvim_create_autocmd("LspDetach", {
    group = group,
    callback = function(ev)
      local id = ev.data.client_id
      vim.schedule(function()
        local client = vim.lsp.get_client_by_id(id)
        if client and next(client.attached_buffers) then
          return
        end
        for key, owner in pairs(active) do
          if owner == id then
            finish(key)
          end
        end
      end)
    end,
  })
end

function M.setup(opts)
  if M.initialized then
    return true
  end
  local ok, err = M.check_devon()
  if not ok then
    vim.notify(err, vim.log.levels.ERROR)
    return false
  end
  opts = opts or {}
  M.register_ui_input = opts.register_ui_input ~= false
  M.register_ui_select = opts.register_ui_select ~= false
  M.theme = require("azalea.ui.theme")
  require("devon").setup(vim.tbl_extend("force", M.theme, {
    on_status_change = function()
      vim.cmd.redrawstatus()
    end,
  }))
  require("azalea.ui.preview").setup()
  vim.diagnostic.config({ float = { border = M.theme.border } })
  if M.register_ui_input then
    local input = require("mini.input")
    local view = input.gen_view.floatwin({
      adjust_config = function(_, config)
        config.border = M.theme.border
        return config
      end,
    })
    input.setup({ handlers = { view = view } })
    M.input_adapter = vim.ui.input
  end
  if M.register_ui_select then
    M.select_adapter = register_select()
  end
  if not require("azalea.config").options.features.fidget then
    register_progress()
  end
  M.initialized = true
  return true
end

return M
