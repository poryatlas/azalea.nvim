local function defaults()
  return {
    icon_style = "ascii",
    statusline = { style = "powerline" },
    autoformat = false,
    largefile = { max_bytes = 1048576, max_lines = 25000 },
    browser = { layout = "shared", follow = "gentle", sources = {}, kinds = {} },
    navigation = { gd = "lsp" },
    completion = { confirm = "ctrl-y" },
    keyhelp = { auto_popup = false, delay = 400, level = "standard" },
    sessions = { auto_save = false, auto_restore = false },
    features = {
      oil = false,
      window_keys = false,
      mini_ai = false,
      mini_pairs = false,
      mini_tabline = false,
      mini_notify = false,
      ts_comments = false,
      quicker = false,
      treesitter_context = false,
      render_markdown = false,
      aerial = false,
      fidget = false,
      lazydev = false,
      clangd_extensions = false,
      friendly_snippets = false,
      nvim_lint = false,
      codediff = false,
      mason = false,
      osc52_bidirectional = false,
    },
    tools = { octo = false, leetcode = false, lazygit = false },
    toolchains = {},
    managed = {},
    projects = {},
  }
end

local M = { options = defaults(), diagnostics = {}, state = "absent" }

local function nonempty(value)
  return type(value) == "string" and value ~= ""
end

local function warn(field, expected)
  table.insert(M.diagnostics, { level = "warn", message = field .. " expected " .. expected })
end

local function container(value, field)
  if type(value) == "table" then
    return value
  end
  if value ~= nil then
    warn(field, "a table")
  end
  return {}
end

local function toolchains(value, field)
  local result = {}
  for name, path in pairs(container(value, field)) do
    if nonempty(name) and nonempty(path) then
      result[name] = path
    else
      -- Preserve an explicitly broken binding so consumers cannot fall through to PATH.
      if nonempty(name) then
        result[name] = ""
      end
      warn(field .. "." .. tostring(name), "a nonempty tool name and path")
    end
  end
  return result
end

local function valid_server(record)
  if type(record) ~= "table" or (record.server ~= "clangd" and record.server ~= "ccls") or not nonempty(record.cmd) then
    return false
  end
  if record.args ~= nil then
    if type(record.args) ~= "table" or not vim.islist(record.args) then
      return false
    end
    for _, arg in ipairs(record.args) do
      if type(arg) ~= "string" or arg:find("\0", 1, true) then
        return false
      end
    end
  end
  return true
end

local function project(key, value)
  local field = "projects[" .. tostring(key) .. "]"
  if not nonempty(key) or key:find("\0", 1, true) or type(value) ~= "table" then
    warn(field, "a nonempty root path and a table")
    return
  end
  -- Preserve literal project names. Expanding a glob can attach a trusted
  -- toolchain to a different checkout (for example repo[1] versus repo1).
  local literal = vim.startswith(key, "~/") and vim.env.HOME and (vim.env.HOME .. key:sub(2)) or key
  local root = vim.startswith(literal, "/") and vim.uv.fs_realpath(literal)
  if not root then
    local ok, expanded = pcall(vim.fn.expand, vim.fn.escape(key, [[\*?[]{}]]))
    if not ok or not nonempty(expanded) then
      warn(field, "an expandable root path")
      return
    end
    root = vim.uv.fs_realpath(expanded) or vim.fs.normalize(expanded, { expand_env = false })
  end
  local entry = { toolchains = toolchains(value.toolchains, field .. ".toolchains") }
  if value.cpp_lsp ~= nil then
    if valid_server(value.cpp_lsp) then
      entry.cpp_lsp = value.cpp_lsp
    else
      entry.invalid_cpp_lsp = true
      warn(field .. ".cpp_lsp", "clangd or ccls, a cmd path and an optional list of string args")
    end
  end
  M.options.projects[root] = entry
end

local choices = {
  ["statusline.style"] = { "powerline", "slant", "bubbles", "blocks" },
  ["navigation.gd"] = { "lsp", "native" },
  ["browser.layout"] = { "shared", "stacked" },
  ["browser.follow"] = { "gentle", "static", "full" },
  ["completion.confirm"] = { "ctrl-y", "enter", "tab" },
  ["keyhelp.level"] = { "minimal", "standard", "extended" },
}

local function preferences(key, value)
  local out = M.options[key]
  for name, setting in pairs(container(value, key)) do
    local field = key .. "." .. tostring(name)
    local allowed = choices[field]
    if field == "browser.kinds" then
      for ft, kinds in pairs(container(setting, field)) do
        local valid = nonempty(ft) and type(kinds) == "table" and vim.islist(kinds) and #kinds > 0
        if valid then
          for _, kind in ipairs(kinds) do
            if not nonempty(kind) or (kind ~= "TypeAlias" and not vim.lsp.protocol.SymbolKind[kind]) then
              valid = false
              break
            end
          end
        end
        if valid then
          out.kinds[ft] = kinds
        else
          warn(field .. "." .. tostring(ft), "a nonempty list of symbol kind names")
        end
      end
    elseif field == "browser.sources" then
      for ft, source in pairs(container(setting, field)) do
        if nonempty(ft) and (source == "treesitter" or source == "lsp") then
          out.sources[ft] = source
        else
          warn(field .. "." .. tostring(ft), "a filetype with source treesitter or lsp")
        end
      end
    elseif allowed then
      if vim.tbl_contains(allowed, setting) then
        out[name] = setting
      else
        warn(field, table.concat(allowed, " or "))
      end
    elseif
      field == "keyhelp.delay"
      and type(setting) == "number"
      and setting >= 0
      and setting <= 10000
      and setting % 1 == 0
    then
      out.delay = setting
    elseif type(out[name]) == "boolean" and type(setting) == "boolean" then
      out[name] = setting
    else
      warn(field, "a supported preference and value")
    end
  end
end

local function apply(profile)
  local out = M.options
  for key, value in pairs(profile) do
    if key == "colorscheme" and nonempty(value) then
      out.colorscheme = value
    elseif key == "icon_style" and (value == "ascii" or value == "glyph") then
      out.icon_style = value
    elseif key == "autoformat" and type(value) == "boolean" then
      out.autoformat = value
    elseif
      key == "browser"
      or key == "completion"
      or key == "keyhelp"
      or key == "sessions"
      or key == "navigation"
      or key == "statusline"
    then
      preferences(key, value)
    elseif key == "features" or key == "tools" then
      for name, enabled in pairs(container(value, key)) do
        if out[key][name] ~= nil and type(enabled) == "boolean" then
          out[key][name] = enabled
        else
          warn(key .. "." .. tostring(name), "a known boolean switch")
        end
      end
    elseif key == "largefile" then
      for name, limit in pairs(container(value, key)) do
        if out.largefile[name] and type(limit) == "number" and limit > 0 and limit % 1 == 0 then
          out.largefile[name] = limit
        else
          warn("largefile." .. tostring(name), "a positive integer for max_bytes or max_lines")
        end
      end
    elseif key == "toolchains" then
      out.toolchains = toolchains(value, key)
    elseif key == "managed" then
      -- Validate each record on selection. Dropping a malformed record here
      -- would silently authorize the corresponding PATH executable.
      out.managed = container(value, key)
    elseif key == "projects" then
      for root, entry in pairs(container(value, key)) do
        project(root, entry)
      end
    else
      warn(tostring(key), "a supported local option and value")
    end
  end
end

-- Read exactly this installation's trusted profile, including in installer probes.
function M.load(opts)
  M.options, M.diagnostics, M.state = defaults(), {}, "absent"
  local path = (opts and opts.config_root or vim.fn.stdpath("config")) .. "/lua/azalea/local.lua"
  local stat, err, code = vim.uv.fs_stat(path)
  if not stat and code == "ENOENT" and not vim.uv.fs_lstat(path) then
    return M.options
  end
  if stat and stat.type == "file" then
    local chunk
    chunk, err = loadfile(path)
    if chunk then
      local ok, result = pcall(chunk)
      if ok and type(result) == "table" then
        apply(result)
        M.state = "loaded"
        return M.options
      end
      err = ok and "expected a returned table" or tostring(result)
    end
  end
  M.state = "error"
  local message = path .. ": " .. (err or "expected a regular file")
  M.diagnostics[1] = { level = "error", message = message }
  vim.schedule(function()
    vim.notify("Azalea is using defaults. " .. message, vim.log.levels.WARN)
  end)
  return M.options
end

return M
