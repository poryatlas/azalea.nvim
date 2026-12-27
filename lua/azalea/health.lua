local M = {}
local uv, h = vim.uv, vim.health
local config = require("azalea.config")
local tools = require("azalea.core.toolchains")
local ms = 1e6

-- Each direct child has its own absolute deadlines. A descendant can keep a
-- pipe open even after is_closing() becomes true, delaying the exit callback.
function M._probe(jobs, cutoff)
  local pending, frozen = 0, false
  local function launch(job)
    local start = uv.hrtime()
    if cutoff - start <= 150 * ms then
      job.error = "skipped at deadline"
      return
    end
    local term = math.min(start + 1800 * ms, cutoff - 150 * ms)
    pending = pending + 1
    local ok, child = pcall(vim.system, job.cmd, { text = true }, function(result)
      if frozen or uv.hrtime() >= cutoff then
        return
      end
      pending = pending - 1
      if not job.error then
        job.result = result
      end
    end)
    if not ok then
      pending = pending - 1
      job.error = tostring(child)
      return
    end
    job.child = child
    job.timer = assert(uv.new_timer())
    local function arm(deadline, signal)
      local function fire()
        if frozen or child:is_closing() then
          return
        end
        job.error = "timed out"
        child:kill(signal)
        if signal == 15 then
          arm(term + 150 * ms, 9)
        end
      end
      local left = deadline - uv.hrtime()
      if left > 0 then
        job.timer:start(math.ceil(left / ms), 0, fire)
      else
        fire()
      end
    end
    arm(term, 15)
  end

  -- Always release child processes and timers, including on interrupted waits.
  local ok, err = pcall(function()
    for _, job in ipairs(jobs) do
      launch(job)
    end
    local remaining = math.floor((cutoff - uv.hrtime()) / ms)
    if pending > 0 and remaining > 0 then
      vim.wait(remaining, function()
        return pending == 0
      end, 5)
    end
  end)
  frozen = true
  for _, job in ipairs(jobs) do
    if job.child and not job.child:is_closing() then
      job.child:kill(9)
    end
    if job.timer then
      job.timer:stop()
      job.timer:close()
    end
  end
  if not ok then
    error(err)
  end
  for _, job in ipairs(jobs) do
    local r = job.result
    if not r then
      job.error = job.error or "timed out"
    elseif r.code ~= 0 or r.signal ~= 0 or vim.trim(r.stdout or "") == "" then
      job.error = vim.trim(r.stderr or ""):match("[^\n]+") or "no usable output"
    else
      job.value = vim.trim(r.stdout):match("[^\n]+")
    end
  end
end

local function context()
  local origin = vim.b.azalea_health_source
  if origin and vim.api.nvim_buf_is_valid(origin.buf) and vim.api.nvim_win_is_valid(origin.win) then
    return require("azalea.core.root").resolve(origin.buf, origin.cwd), tools.project(origin.buf)
  end
end

local function baseline()
  h.start("Editor and local configuration")
  local version = ("Neovim %s (minimum 0.12.0, reference 0.12.6)"):format(vim.version())
  if vim.fn.has("nvim-0.12") == 1 then
    h.ok(version)
  else
    h.error(version)
  end
  h.info(vim.fn.stdpath("config") .. "/lua/azalea/local.lua " .. config.state)
  for _, d in ipairs(config.diagnostics) do
    h[d.level](d.message)
  end
  local ui2 = package.loaded["vim._core.ui2"]
  local active = ui2 and ui2.cfg and ui2.cfg.enable
  local clipboard = config.options.features.osc52_bidirectional and "bidirectional" or "copy-only"
  local message = ("truecolor=%s OSC 52 %s mouse=%q winborder=%q ui2=%s"):format(
    vim.o.termguicolors,
    clipboard,
    vim.o.mouse,
    vim.o.winborder,
    active and "on" or "off"
  )
  if active or vim.o.mouse ~= "" or vim.o.winborder ~= "" or vim.o.clipboard ~= "" then
    h.warn(message)
  else
    h.ok(message)
  end
end

local function collect(root, project, cutoff, project_error)
  local jobs, selected, plugins = {}, {}, {}
  local function probe(cmd)
    local job = { cmd = cmd }
    jobs[#jobs + 1] = job
    return job
  end
  -- Reserve two seconds for the concurrent probes even on uncached
  -- managed toolchains. Health must never initialize a language server.
  local deadline = cutoff - 2000 * ms
  local function register(tool, optional)
    tool.optional = optional
    if tool.status == "ok" then
      tool.version = probe({ tool.path, "--version" })
    end
    selected[tool.name] = tool
  end
  for _, name in ipairs({ "fzf", "rg", "fd" }) do
    register(tools.resolve(name, { root = root, deadline = deadline }))
  end
  if project_error then
    -- A broken path cannot identify a trusted project. Skip its probes.
    register({ name = "git", status = "broken", source = "project", managed_tier = "unverified", error = project_error })
  else
    register(tools.resolve("git", { root = project or root, deadline = deadline }))
    local binding = { root = project, deadline = deadline }
    register(tools.cpp(project, deadline), true)
    register(tools.resolve("clang_format", binding), true)
    if config.options.features.nvim_lint then
      register(tools.resolve("shellcheck", binding), true)
    end
  end
  for _, p in ipairs(require("azalea.plugin_manifest")) do
    if require("azalea.lazy").selected(p) then
      local dir = vim.fn.stdpath("data") .. "/lazy/" .. p.name
      local item = { name = p.name, dir = dir }
      if vim.fn.isdirectory(dir) == 1 and selected.git.status == "ok" then
        item.head = probe({ selected.git.path, "-C", dir, "rev-parse", "HEAD" })
      end
      plugins[#plugins + 1] = item
    else
      h.info(p.name .. " disabled")
    end
  end
  M._probe(jobs, cutoff)
  for _, job in ipairs(jobs) do
    if job.error then
      h.warn(table.concat(job.cmd, " ") .. " " .. job.error)
    end
  end
  return selected, plugins
end

local function check_plugin(item, lock, git)
  local name = item.name
  local entry = item.dir .. "/" .. require("azalea.lazy").entry(name)
  local valid = false
  if vim.fn.filereadable(entry) ~= 1 then
    h.error("missing " .. entry)
  else
    local chunk, err
    if entry:match("%.json$") then
      chunk, err = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(entry), "\n"))
      end)
    elseif entry:match("%.vim$") then
      chunk = vim.fn.exists("*FugitiveHead") == 1
      err = "Fugitive not loaded"
    else
      chunk, err = loadfile(entry)
    end
    if not chunk then
      h.error("Invalid " .. entry .. " " .. err)
    else
      valid = true
    end
  end
  local sha = item.head and item.head.value
  if not sha or #sha ~= 40 or not sha:match("^[0-9a-f]+$") then
    h.warn(name .. " unverified (" .. (git.error or (item.head and item.head.error) or "no Git SHA") .. ")")
    valid = false
  elseif type(lock[name]) ~= "table" or sha ~= lock[name].commit then
    local expected = type(lock[name]) == "table" and lock[name].commit
    h.error(name .. " sha-mismatch, expected " .. tostring(expected or "a locked commit") .. ", got " .. sha)
    valid = false
  else
    h.ok(name .. " verified " .. sha)
  end
  local lazy = package.loaded["lazy.core.config"]
  local spec = lazy and lazy.plugins[name]
  local scheme = config.options.colorscheme
  if name == "catppuccin" and scheme and not scheme:match("^catppuccin") then
    h.info(name .. " intentionally-inactive")
  elseif spec and spec._.loaded or name == "lazy.nvim" and package.loaded.lazy then
    h.info(name .. " loaded")
  elseif valid and spec then
    h.info(name .. " lazy-ready")
  else
    h.info(name .. " inactive")
  end
end

local function environment(selected, path)
  h.start("Tools and temporary storage")
  for _, tool in vim.spairs(selected) do
    local description = ("%s (%s, %s) "):format(tool.name, tool.source, tool.managed_tier)
    if tool.status ~= "ok" then
      local report = tool.optional and tool.status == "missing" and h.warn or h.error
      report(description .. tool.error)
    else
      local version = tool.version.value
      description = description .. tool.path .. " " .. (version or tool.version.error)
      if not version then
        h.warn(description)
      elseif tool.optional and not version:lower():find(tool.name:gsub("_", "-"), 1, true) then
        h.error(description .. " (unexpected executable, check the binding)")
      elseif tool.name == "fzf" and not tools.fzf_supported(version) then
        h.error(description .. " (need >= 0.36.0)")
      else
        h.ok(description)
      end
    end
  end
  if vim.env.PATH == path then
    h.ok("PATH unchanged")
  else
    h.error("PATH changed")
  end
  local tmp = vim.env.TMPDIR or "/tmp"
  local stat = uv.fs_statfs(tmp)
  if not stat or vim.fn.filewritable(tmp) ~= 2 or stat.bavail == 0 or stat.ffree == 0 then
    h.error("Check TMPDIR permissions, disk and inodes at " .. tmp)
  else
    h.ok(("TMPDIR %s writable, %d blocks and %d inodes available"):format(tmp, stat.bavail, stat.ffree))
  end
end

local function base_ui()
  h.start("Base UI")
  local ui = require("azalea.ui")
  local devon = package.loaded.devon
  local ok, err = ui.check_devon(devon or false)
  local function ready(name, active, reason)
    if active then
      h.ok("Base UI: " .. name)
    else
      h.warn("Base UI: " .. name .. " " .. reason)
    end
  end
  ready(
    "devon.nvim (api_level=" .. tostring(devon and devon.api_level) .. ")",
    ok and ui.initialized,
    err or "not initialized"
  )
  local function adapter(name, enabled, actual, expected)
    if enabled == false then
      h.info("INFO Base UI: " .. name .. " (disabled by host options)")
    else
      ready(name, actual == expected and type(actual) == "function", "adapter unavailable")
    end
  end
  adapter("mini.input", ui.register_ui_input, vim.ui.input, ui.input_adapter)
  adapter("fzf-lua vim.ui.select", ui.register_ui_select, vim.ui.select, ui.select_adapter)
  ready("devon table", devon and devon.table and type(devon.table.new) == "function", "unavailable")
  ready(
    "devon status",
    devon
      and type(devon.status) == "function"
      and type(ui.status_segment) == "function"
      and MiniStatusline
      and type(ui.statusline_active) == "function"
      and ui.statusline_active == MiniStatusline.config.content.active,
    "statusline unavailable"
  )
end

function M.check()
  local cutoff = uv.hrtime() + 4600 * ms
  local path = vim.env.PATH
  local root, project, project_error = context()
  baseline()
  h.start("Selected plugin checkouts")
  h.info(root and "Project " .. root or "Source unavailable (host-only)")
  local ok, lock = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(vim.fn.stdpath("config") .. "/lazy-lock.json"), "\n"))
  end)
  if not ok or type(lock) ~= "table" then
    h.error("Cannot read lazy-lock.json")
    lock = {}
  end
  local selected, plugins = collect(root, project, cutoff, project_error)
  for _, plugin in ipairs(plugins) do
    check_plugin(plugin, lock, selected.git)
  end
  environment(selected, path)
  h.info("C/C++ save formatting " .. (config.options.autoformat and "enabled" or "disabled"))
  require("azalea.treesitter").health()
  for _, name in ipairs({ "codediff", "mason" }) do
    if config.options.features[name] then
      local native = require("azalea.optional.native")
      local available, reason = native.probe(name)
      if available and name == "codediff" then
        available, reason = native.engine()
      end
      if available then
        h.ok(name .. " prerequisites found")
      else
        h.warn(reason)
      end
    end
  end
  base_ui()
end

return M
