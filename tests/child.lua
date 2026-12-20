-- Run an independent startup against a copy of the verified disposable install.
-- The parent test already owns the network namespace and cleans its HOME.
return function(suite, scenario, opts)
  opts = opts or {}
  local root = assert(vim.uv.fs_mkdtemp(vim.env.HOME .. "/case.XXXXXX"))
  local app = "azalea-child"
  local env = { HOME = root, NVIM_APPNAME = app, AZALEA_TEST_SUITE = suite, AZALEA_SCENARIO = scenario }
  for _, name in ipairs({ "CONFIG", "DATA", "STATE", "CACHE" }) do
    env["XDG_" .. name .. "_HOME"] = root .. "/" .. name:lower()
  end
  -- Neovim and fzf-lua require short Unix socket names.
  env.XDG_RUNTIME_DIR = root .. "/r"
  vim.fn.mkdir(env.XDG_RUNTIME_DIR, "p", 448)
  for _, kind in ipairs({ "config", "data" }) do
    if not (kind == "data" and opts.unprovisioned) then
      local path = root .. "/" .. kind
      vim.fn.mkdir(path)
      local result = vim.system({ "cp", "-a", "--", vim.fn.stdpath(kind), path .. "/" .. app }):wait()
      assert(result.code == 0, result.stderr)
    end
  end
  if opts.profile then
    local name = env.XDG_CONFIG_HOME .. "/" .. app .. "/lua/azalea/local.lua"
    assert(vim.fn.writefile({ opts.profile }, name) == 0)
  end
  local argv = {
    assert(vim.env.NVIM_BIN),
    "--headless",
    "-i",
    "NONE",
    "--cmd",
    opts.rgb and "set termguicolors" or "set notermguicolors",
  }
  if opts.before then
    vim.list_extend(argv, { "--cmd", "lua " .. opts.before })
  end
  vim.list_extend(argv, { "-c", 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/after_enter.lua")' })
  local result = vim.system(argv, { cwd = root, env = env, text = true }):wait(15000)
  assert(result.code == 0 and vim.fn.filereadable(root .. "/passed") == 1, scenario .. " " .. result.stderr)
  assert(vim.fn.delete(root, "rf") == 0)
  return result.stderr
end
