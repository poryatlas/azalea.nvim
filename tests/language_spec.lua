local api, fn, uv = vim.api, vim.fn, vim.uv
local tools = require("azalea.core.toolchains")
local options = require("azalea.config").options
local path, home = vim.env.PATH, vim.env.HOME
assert(not options.autoformat)
assert(vim.lsp.is_enabled("clangd") and vim.lsp.is_enabled("ccls"))
assert(vim.lsp.config.clangd.capabilities.textDocument.completion.editsNearCursor)
local blink = require("blink.cmp.config")
assert(blink.fuzzy.implementation == "lua" and not blink.fuzzy.prebuilt_binaries.download)
assert(not blink.sources.providers.snippets.opts.friendly_snippets)
assert(not blink.sources.providers.lazydev)

local docs = blink.completion.documentation
assert(not blink.completion.list.selection.auto_insert())
assert(docs.auto_show and docs.auto_show_delay_ms == 300 and docs.update_delay_ms == 300)
local mappings = require("blink.cmp.keymap").get_mappings
local keys = mappings(blink.keymap, "default")
assert(keys["<C-y>"][1] == "select_and_accept" and keys["<C-e>"][1] == "cancel")
assert(keys["<C-n>"][1] == "select_next" and keys["<C-p>"][1] == "select_prev")
assert(not keys["<CR>"] and keys["<Tab>"][1] == "snippet_forward")
for mode, key in pairs({ enter = "<CR>", tab = "<Tab>" }) do
  options.completion.confirm = mode
  local alternate = mappings(require("azalea.plugins.language")[1].opts().keymap, "default")
  assert(alternate[key][1] == "accept" and alternate[key][#alternate[key]] == "fallback")
  assert(alternate["<C-y>"][1] == "select_and_accept")
  assert(vim.list_contains(alternate["<Tab>"], "snippet_forward"))
end
options.completion.confirm = "ctrl-y"

local function check_diagnostics()
  vim.cmd.enew()
  api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two" })
  local ns = api.nvim_create_namespace("azalea.test.inline")
  local messages = {
    { lnum = 0, col = 0, message = "first\nextra detail" },
    { lnum = 1, col = 0, message = string.rep("甲", 100) },
  }
  vim.diagnostic.set(ns, 0, messages)
  local text = vim.diagnostic.get_namespace(ns).user_data.virt_text_ns
  for row = 1, 2 do
    api.nvim_win_set_cursor(0, { row, 0 })
    -- Native current_line uses CursorMoved on 0.12 and CursorHold on 0.13.
    api.nvim_exec_autocmds("CursorMoved", { buffer = 0 })
    api.nvim_exec_autocmds("CursorHold", { buffer = 0 })
    local marks = api.nvim_buf_get_extmarks(0, text, 0, -1, { details = true })
    assert(#marks == 1 and marks[1][2] == row - 1, vim.inspect(marks))
    local chunks = marks[1][4].virt_text
    local expected = row == 1 and "first" or string.rep("甲", 77) .. "..."
    assert(vim.trim(chunks[#chunks][1]) == expected)
  end
  assert(vim.diagnostic.get(0, { namespace = ns, lnum = 0 })[1].message == messages[1].message)
  vim.b.azalea_largefile = true
  vim.diagnostic.set(ns, 0, messages)
  assert(#api.nvim_buf_get_extmarks(0, text, 0, -1, {}) == 0)
  vim.cmd.bwipeout({ bang = true })
end
check_diagnostics()

local dir = home .. "/C++ [1]"
fn.mkdir(dir .. "/src", "p")
assert(uv.fs_symlink(dir, home .. "/alias"))
local missing, formatter = dir .. "/missing", dir .. "/custom formatter"
local log = dir .. "/args"
fn.writefile({ "#!/bin/sh", 'printf "%s\\n" "$@" >>"$HOME/C++ [1]/args"', "tr a-z A-Z" }, formatter)
assert(fn.setfperm(formatter, "rwx------") == 1)
local original_tools, original_projects = options.toolchains, options.projects
-- Load invalid declarations into a separate profile without replacing the live options.
local profile = home .. "/sample-profile"
fn.mkdir(profile .. "/lua/azalea", "p")
fn.writefile({
  [[return { toolchains = { clang_format = false }, projects = {]],
  [[  ["~/alias"] = { cpp_lsp = { server = "unknown", cmd = "/bin/true" } },]],
  [[} }]],
}, profile .. "/lua/azalea/local.lua")
local sample = dofile(fn.stdpath("config") .. "/lua/azalea/config.lua").load({ config_root = profile })
options.toolchains, options.projects = sample.toolchains, sample.projects
assert(tools.resolve("clang_format").status == "broken")
assert(tools.cpp(dir).status == "broken")
options.toolchains.clang_format = "/bin/false"
options.projects[home] = { toolchains = { clang_format = "/bin/false" } }
options.projects[dir] = { toolchains = { clang_format = formatter }, cpp_lsp = { server = "ccls", cmd = missing } }
local cpp = tools.cpp(dir)
assert(cpp.name == "ccls" and cpp.status == "broken" and cpp.source == "project")
local file = home .. "/alias/src/my file.cpp"
vim.cmd.edit(file)
assert(tools.project() == dir)
-- Drain scheduled LSP starts before asserting that the broken override halted selection.
local drained = false
vim.schedule(function()
  drained = true
end)
assert(vim.wait(1000, function()
  return drained
end))
assert(#vim.lsp.get_clients({ bufnr = 0, _uninitialized = true }) == 0)
api.nvim_set_current_line("abc")
vim.cmd.write()
assert(fn.filereadable(log) == 0)
api.nvim_feedkeys(vim.keycode("<leader>cf"), "xt", false)
assert(api.nvim_get_current_line() == "ABC")
assert(vim.deep_equal(fn.readfile(log), { "-assume-filename", api.nvim_buf_get_name(0) }))
local notices, notify = {}, vim.notify
vim.notify = function(msg)
  notices[#notices + 1] = msg
end
options.projects[dir].toolchains.clang_format = missing
api.nvim_set_current_line("abc")
api.nvim_feedkeys(vim.keycode("<leader>cf"), "xt", false)
vim.notify = notify
assert(table.concat(notices):find(missing, 1, true))
assert(api.nvim_get_current_line() == "abc" and #fn.readfile(log) == 2)
-- A new subtree reached through a symlink still belongs to the physical
-- project. Neither a missing parent nor a dangling link authorizes host tools.
local subtree = home .. "/alias/new/deeper"
vim.cmd.file(subtree .. "/new.cpp")
assert(tools.project_dir(subtree) == dir and tools.project() == dir)
assert(tools.cpp(tools.project()).status == "broken")
assert(require("azalea.lang.cpp").formatter(0).command == "")
assert(uv.fs_symlink(missing, home .. "/dangling"))
vim.cmd.file(home .. "/dangling/sub/new.cpp")
local project, err = tools.project()
assert(not project and err)
assert(require("azalea.lang.cpp").formatter(0).command == "")
options.toolchains, options.projects = original_tools, original_projects
assert(vim.env.PATH == path)
vim.cmd.bwipeout({ bang = true })

-- A local record is an explicit assertion about one artifact. Even a working
-- host PATH entry must not mask a stale digest, ABI or platform declaration.
local function check_managed()
  local original = options.managed
  local binary = dir .. "/managed [sh]"
  local contents = "#!/bin/sh\nexit 0\0\n"
  local function write(data)
    local f = assert(io.open(binary, "wb"))
    assert(f:write(data))
    assert(f:close())
    assert(fn.setfperm(binary, "rwx------") == 1)
  end
  write(contents)
  local record = {
    path = binary,
    platform = "Linux-" .. uv.os_uname().machine,
    glibc = "2.0",
    sha256 = fn.sha256(contents):upper(),
  }
  fn.writefile(
    vim.split("return " .. vim.inspect({ managed = { sh = record } }), "\n"),
    profile .. "/lua/azalea/local.lua"
  )
  local config = dofile(fn.stdpath("config") .. "/lua/azalea/config.lua")
  options.managed = config.load({ config_root = profile }).managed
  assert(#config.diagnostics == 0)
  local function fast_resolve()
    local ok, tool
    local timer = assert(uv.new_timer())
    timer:start(0, 0, function()
      ok, tool = pcall(tools.resolve, "sh")
      timer:close()
    end)
    assert(vim.wait(1000, function()
      return ok ~= nil
    end))
    assert(ok, vim.inspect(tool))
    return tool
  end
  assert(fast_resolve().status == "broken")
  assert(tools.resolve("sh", { deadline = 0 }).error:find("deadline"))
  local verified = tools.resolve("sh")
  assert(verified.status == "ok" and verified.path == binary and verified.source == "managed", vim.inspect(verified))
  assert(verified.managed_tier == "verified")
  assert(fast_resolve().path == binary)
  assert(tools.resolve("sh", { deadline = 0 }).status == "ok", "verified digest was not cached")
  for field, value in pairs({
    platform = "Linux-unsupported",
    glibc = "999.0",
    sha256 = string.rep("0", 64),
    path = missing,
  }) do
    options.managed.sh[field] = value
    local rejected = tools.resolve("sh")
    assert(rejected.status == "broken" and rejected.managed_tier == "rejected" and rejected.error, field)
    options.managed.sh[field] = record[field]
  end
  -- Force a distinct mtime even on a coarse filesystem.
  write(contents:gsub("exit 0", "exit 1"))
  assert(uv.fs_utime(binary, 1, 1))
  local drift = tools.resolve("sh")
  assert(drift.status == "broken" and drift.error:find("SHA%-256"))
  -- Health must diagnose drift without launching the changed artifact.
  options.managed.clang_format = record
  local system, invoked = vim.system, false
  vim.system = function(cmd, ...)
    invoked = invoked or cmd[1] == binary
    return system(cmd, ...)
  end
  local report = dofile(vim.env.AZALEA_ROOT .. "/tests/health_report.lua")
  local text = table.concat(report(), "\n")
  vim.system = system
  assert(not invoked and text:find("managed.clang_format: SHA-256 mismatch", 1, true), text)
  options.managed.sh = false
  assert(tools.resolve("sh").status == "broken")
  options.toolchains.sh = "/bin/true"
  options.projects[dir] = { toolchains = { sh = "/bin/false" } }
  assert(tools.resolve("sh", { root = dir }).path == "/bin/false")
  assert(tools.resolve("sh").path == "/bin/true")
  options.toolchains.sh, options.projects[dir], options.managed.sh = nil, nil, nil
  assert(tools.resolve("sh").source == "host_path")
  options.managed = original
  assert(vim.env.PATH == path)
end
check_managed()
