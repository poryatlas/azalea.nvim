-- Full opt-in profile, post-VimEnter. Never open Mason's online registry.
local api = vim.api
local options = require("azalea.config").options
local plugins = require("lazy.core.config").plugins
local path = assert(vim.env.AZALEA_TEST_PATH or vim.g.azalea_test_path)
assert(vim.env.PATH == path)
assert(vim.tbl_count(plugins) == 28 and not plugins["plenary.nvim"] and not plugins["nui.nvim"])

-- Reuse the installed data to catch accidental activation of an unselected
-- checkout left on disk after a profile change. Only copy shipped sources.
local home = vim.fn.tempname()
local target = home .. "/" .. vim.env.NVIM_APPNAME
vim.fn.mkdir(target, "p")
local source = vim.fn.stdpath("config")
local copy =
  vim.system({ "cp", "-R", source .. "/init.lua", source .. "/lazy-lock.json", source .. "/lua", target }):wait()
assert(copy.code == 0, copy.stderr)
local profile = target .. "/lua/azalea/local.lua"
vim.fn.delete(profile)
local switches = { "none" }
for name in pairs(options.features) do
  if name ~= "osc52_bidirectional" then
    switches[#switches + 1] = name
  end
end
assert(#switches == 19)
for _, name in ipairs(switches) do
  if name ~= "none" then
    assert(vim.fn.writefile({ ("return { features = { %s = true } }"):format(name) }, profile) == 0)
  end
  local env = {
    XDG_CONFIG_HOME = home,
    AZALEA_FEATURE = name,
    AZALEA_TEST_PATH = path,
    VSCODE_DIFF_NO_AUTO_INSTALL = "0",
    CODEDIFF_WATCHER_NO_AUTO_INSTALL = "0",
  }
  local run = 'lua dofile(vim.env.AZALEA_ROOT .. "/tests/optional_selection.lua")'
  local child = vim.system({ vim.v.progpath, "--headless", "-i", "NONE", "-c", run }, { env = env }):wait(10000)
  assert(child.code == 0 and child.signal == 0, name .. ": " .. child.stderr)
end
assert(vim.fn.delete(home, "rf") == 0)

assert(MiniPairs and MiniTabline and MiniAi and MiniNotify)
api.nvim_set_current_line("(one) x (two)")
for key, selected in pairs({ aN = "(two)", iN = "two", aL = "(one)", iL = "one" }) do
  for _, sequence in ipairs({ "v" .. key .. ")y", "y" .. key .. ")" }) do
    api.nvim_win_set_cursor(0, { 1, 6 })
    vim.cmd.normal(sequence)
    assert(vim.fn.getreg('"') == selected, sequence)
  end
end
vim.cmd.enew({ bang = true })
for _, lhs in ipairs({ "an", "in" }) do
  assert(vim.fn.maparg(lhs, "x", false, true).desc:find("node"), lhs)
end
for _, lhs in ipairs({ "a", "i", "af", "if", "ac", "ic", "aa", "ia" }) do
  for _, mode in ipairs({ "x", "o" }) do
    assert(vim.fn.maparg(lhs, mode) == "", lhs)
  end
end
assert(not MiniNotify.config.lsp_progress.enable and MiniNotify.config.window.config.border == "none")
local fidget = assert(package.loaded.fidget)
assert(not fidget.notification.options.override_vim_notify)
assert(vim.fn.exists("#AzaleaProgress#LspProgress") == 0)
assert(vim.iter(api.nvim_get_autocmds({ event = "LspProgress" })):any(function(autocmd)
  return autocmd.desc == "Fidget LSP progress handler"
end))
local ui = require("azalea.ui")
ui.notify("Building", nil, { key = "optional:build" })
assert(ui.status_segment():find("Building", 1, true))
ui.notify("", nil, { key = "optional:build", done = true, clear_after_ms = 0 })
local group = fidget.progress.options.notification_group
assert(group({ lsp_client = { name = "clangd", id = 1 } }) ~= group({ lsp_client = { name = "clangd", id = 2 } }))
assert(package.loaded["ts-comments"] and vim.filetype.get_option("cpp", "commentstring") == "// %s")
local context = assert(package.loaded["treesitter-context"])
assert(context.config.max_lines == 3 and context.enabled())
vim.cmd("TSContext toggle")
assert(not context.enabled())
vim.cmd("TSContext toggle")

vim.cmd.enew()
vim.bo.filetype = "devon_prompt"
assert(vim.b.minipairs_disable)
vim.cmd.enew()
assert(not package.loaded.quicker)
vim.fn.setqflist({ { text = "test", type = "I" } })
vim.cmd.copen()
assert(package.loaded.quicker and not require("quicker.config").highlight.load_buffers)
assert(not require("quicker.config").edit.enabled)
vim.cmd.cclose()
assert(not package.loaded["render-markdown"])
local document = vim.env.HOME .. "/notes.md"
assert(vim.fn.writefile({ "# First heading", "", "**Second**", "", "# Last heading" }, document) == 0)
vim.cmd.AzaleaPlainRead(document)
assert(vim.b.azalea_plain_read and not package.loaded["render-markdown"])
vim.cmd.edit()
local markdown = assert(package.loaded["render-markdown"])
local state = require("render-markdown.state")
local buf = api.nvim_get_current_buf()
local ns = assert(api.nvim_get_namespaces()["render-markdown.nvim"])
local function rendered(enabled, global)
  assert(markdown.get() == (global ~= false) and markdown.get(buf) == enabled)
  assert(
    vim.wait(2000, function()
      local marks = api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})
      return vim.wo.conceallevel == (enabled and 3 or 0) and (#marks > 0) == enabled
    end),
    "Unexpected Markdown decorations"
  )
end
rendered(true)
vim.cmd.AzaleaPlainRead()
rendered(false)
vim.cmd.normal({ "G", bang = true })
api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
rendered(false)
vim.cmd.edit()
rendered(true)
local limit = options.largefile.max_lines
options.largefile.max_lines = api.nvim_buf_line_count(buf)
vim.cmd.edit()
assert(state.ignore(buf) and not context.config.on_attach(buf))
rendered(false)
options.largefile.max_lines = limit
vim.cmd.edit()
rendered(true)
vim.cmd.AzaleaPlainRead()
vim.cmd("RenderMarkdown disable")
vim.cmd.edit()
rendered(false, false)
-- A local override can also be on while the global default stays off.
vim.cmd("RenderMarkdown buf_toggle")
rendered(true, false)
vim.cmd.AzaleaPlainRead()
rendered(false, false)
vim.cmd.edit()
rendered(true, false)
-- A repeated global disable must supersede that local override, even though
-- the global value did not change while the buffer was suspended.
vim.cmd.AzaleaPlainRead()
vim.cmd("RenderMarkdown disable")
vim.cmd.edit()
rendered(false, false)
vim.cmd("RenderMarkdown enable")
rendered(true)
vim.cmd("RenderMarkdown buf_toggle")
rendered(false)
vim.cmd.AzaleaPlainRead()
vim.cmd.edit()
rendered(false)
local function check_ascii(value)
  if type(value) == "string" then
    assert(not value:find("[\128-\255]"), value)
  elseif type(value) == "table" then
    for _, child in pairs(value) do
      check_ascii(child)
    end
  end
end
for _, key in ipairs({ "heading", "bullet", "checkbox", "link", "callout", "pipe_table", "quote", "dash" }) do
  check_ascii(state.config[key])
end
vim.cmd.bwipeout()
vim.cmd.enew()
vim.bo.filetype = "lua"
assert(package.loaded.lazydev and vim.fn.exists(":LazyDev") == 2)
vim.cmd.enew()
vim.cmd("noautocmd setlocal filetype=cpp")
assert(vim.fn.exists(":ClangdAST") == 2 and vim.fn.exists(":AerialToggle") == 2)
require("lazy").load({ plugins = { "aerial.nvim", "clangd_extensions.nvim" } })
require("aerial").sync_load()
assert(require("aerial.config").get_filter_kind_map(api.nvim_get_current_buf()).Namespace)
assert(vim.fn.exists(":ClangdSwitchSourceHeader") == 2)
assert(vim.env.VSCODE_DIFF_NO_AUTO_INSTALL == "1" and vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL == "1")
assert(not package.loaded.mason and not package.loaded.codediff)
local report = table.concat(dofile(vim.env.AZALEA_ROOT .. "/tests/health_report.lua")(), "\n")
assert(not report:find("ERROR") and report:find("codediff.nvim verified", 1, true), report)
assert(report:find("friendly-snippets verified", 1, true) and report:find("mason.nvim verified", 1, true))
assert(not package.loaded.mason and not package.loaded.codediff)
vim.cmd.bwipeout()
local system, systemlist = vim.system, vim.fn.systemlist
require("lazy").load({ plugins = { "mason.nvim", "codediff.nvim" } })
assert(vim.system == system and vim.fn.systemlist == systemlist)
assert(vim.fn.exists(":CodeDiff") == 2 and vim.fn.exists(":Mason") == 2)
if require("azalea.optional.native").probe("mason") then
  assert(require("mason").has_setup and require("mason.settings").current.PATH == "skip")
end
assert(vim.env.PATH == path)
assert(not package.loaded["codediff.core.diff"])
assert(not package.loaded["codediff.core.installer.watcher"])
local native = require("azalea.optional.native")
if native.probe("codediff") then
  assert(not native.engine(), "Fresh install unexpectedly acquired a native engine")
  local notify, warning = vim.notify
  vim.notify = function(msg)
    warning = msg
  end
  vim.cmd("CodeDiff file a.txt b.txt")
  assert(warning and warning:find("CodeDiff install", 1, true))
  assert(vim.deep_equal(vim.fn.getcompletion("CodeDiff ins", "cmdline"), { "install" }))
  local installer = require("codediff.core.installer.libvscode_diff")
  local install, requests = installer.install, {}
  installer.install = function(opts)
    requests[#requests + 1] = opts.force
    return true
  end
  vim.cmd("CodeDiff install")
  vim.cmd("CodeDiff install!")
  vim.cmd("CodeDiff! install")
  installer.install = install
  assert(vim.deep_equal(requests, { false, true, true }))
  assert(not package.loaded["codediff.core.diff"] and not package.loaded["codediff.commands"])

  -- All four Git entry points use the job's repository, even from another cwd.
  local git = require("codediff.core.git")
  local dir = vim.env.HOME .. "/CodeDiff project"
  local executable = dir .. "/bound git"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({
    "#!/bin/sh",
    [[case "$*" in]],
    [[  *--show-toplevel) echo "$HOME/CodeDiff project" ;;]],
    [[  *--branches*) echo bound-branch ;;]],
    [[  apply*) cat >"$HOME/patch" ;;]],
    [[esac]],
  }, executable)
  assert(vim.fn.setfperm(executable, "rwx------") == 1)
  local prev = options.toolchains.git
  options.toolchains.git = dir .. "/missing"
  options.projects[dir] = { toolchains = { git = executable } }
  assert(git.get_git_root_sync(dir) == dir)
  assert(vim.list_contains(git.get_rev_candidates(dir), "bound-branch"))
  local root, applied
  git.get_git_root(dir, function(err, result)
    root = err or result
  end)
  git.apply_patch(dir, "sample patch", {}, function(err)
    applied = err or true
  end)
  assert(vim.wait(2000, function()
    return root and applied
  end))
  assert(root == dir and applied == true and vim.fn.readfile(vim.env.HOME .. "/patch")[1] == "sample patch")
  -- Use the real CodeDiff command tree and completion callbacks. Stub only
  -- the native renderer and the final status request that would open a tab.
  local engine, status = native.engine, git.get_status_with_line_stats
  native.engine = function()
    return true
  end
  package.loaded["codediff.core.diff"] = {}
  local selected
  git.get_status_with_line_stats = function(repo)
    selected = repo
  end
  local quoted = vim.fn.fnameescape(dir)
  local function check_repo(option)
    local line = "CodeDiff " .. option .. quoted
    selected = nil
    vim.cmd(line)
    assert(
      vim.wait(2000, function()
        return selected == dir
      end),
      line
    )
    assert(vim.list_contains(vim.fn.getcompletion(line .. " bound", "cmdline"), "bound-branch"), line)
  end
  for _, option in ipairs({ "-C ", "--repo=", "--repo ", "-C=", "-C" }) do
    check_repo(option)
  end
  local missing = options.toolchains.git
  local other = vim.env.HOME .. "/unrelated"
  vim.fn.mkdir(other, "p")
  options.projects[other] = { toolchains = { git = missing } }
  options.toolchains.git = prev
  check_repo("-C ")
  vim.cmd("noautocmd file " .. vim.fn.fnameescape(other .. "/file"))
  check_repo("--repo=")
  for _, flag in ipairs({ "--base", "-b" }) do
    local line = "CodeDiff -C " .. quoted .. " history " .. flag .. " bound"
    assert(vim.list_contains(vim.fn.getcompletion(line, "cmdline"), "bound-branch"), line)
  end
  for _, line in ipairs({ "CodeDiff", "CodeDiff -- -C", "CodeDiff -- --repo=" .. quoted }) do
    warning = nil
    vim.cmd(line)
    assert(warning and warning:find(missing, 1, true), line)
  end
  vim.cmd("noautocmd enew!")
  local bad = "CodeDiff -C " .. vim.fn.fnameescape(other)
  warning = nil
  vim.cmd(bad)
  assert(warning and warning:find(missing, 1, true))
  assert(vim.tbl_isempty(vim.fn.getcompletion(bad .. " HE", "cmdline")))
  -- A normal repository without an override uses host Git, even when the
  -- window's working directory belongs to a different, broken project.
  local plain, cwd = vim.env.HOME .. "/plain repo", vim.fn.getcwd()
  local function run_git(...)
    local result =
      vim.system({ "git", "-c", "user.name=Test", "-c", "user.email=fixture@example.invalid", ... }):wait(5000)
    assert(result.code == 0, result.stderr)
  end
  run_git("init", "-q", plain)
  run_git("-C", plain, "commit", "--allow-empty", "-qm", "test: seed a revision")
  run_git("-C", plain, "branch", "plain-branch")
  vim.cmd.lcd(other)
  vim.cmd("noautocmd file " .. vim.fn.fnameescape(plain .. "/file"))
  selected, warning = nil, nil
  vim.cmd("CodeDiff")
  assert(
    vim.wait(2000, function()
      return selected == plain
    end),
    warning or "CodeDiff ignored the buffer's Git repository"
  )
  assert(vim.list_contains(vim.fn.getcompletion("CodeDiff plain", "cmdline"), "plain-branch"))
  vim.cmd.lcd(cwd)
  vim.cmd("noautocmd enew!")
  options.projects[other], options.projects[dir] = nil, nil
  options.toolchains.git = missing
  package.loaded["codediff.core.diff"] = nil
  native.engine, git.get_status_with_line_stats = engine, status
  vim.notify = notify
  local blocked_git
  git.apply_patch(dir, "ignored", {}, function(err)
    blocked_git = err
  end)
  assert(vim.wait(2000, function()
    return blocked_git ~= nil
  end))
  assert(blocked_git:find(options.toolchains.git, 1, true))
  assert(vim.fn.readfile(vim.env.HOME .. "/patch")[1] == "sample patch")
  options.toolchains.git = prev
  local blocked
  require("codediff.core.installer.watcher").ensure(function(binary, msg)
    blocked = not binary and msg:find("disabled")
  end)
  assert(blocked or vim.fn.executable("codediff-watcher") == 1 or vim.env.CODEDIFF_WATCHER_PATH)
end
assert(vim.fn.exists(":AzaleaLint") == 2)
vim.cmd.enew()
vim.bo.filetype = "sh"
local executable = vim.env.HOME .. "/fake shellcheck"
vim.fn.writefile({
  "#!/bin/sh",
  "cat >/dev/null",
  [[echo '{"comments":[{"line":1,"column":1,"endLine":1,"endColumn":2,"level":"warning","code":42,"message":"fixture"}]}']],
}, executable)
assert(vim.fn.setfperm(executable, "rwx------") == 1)
options.toolchains.shellcheck = executable
vim.cmd.AzaleaLint()
local ns = require("lint").get_namespace("shellcheck")
assert(vim.wait(2000, function()
  local diagnostic = vim.diagnostic.get(0, { namespace = ns })[1]
  return diagnostic and diagnostic.message == "fixture"
end))
api.nvim_exec_autocmds("LspAttach", { buffer = 0, data = { client_id = -1 }, group = "AzaleaLint" })
assert(#vim.diagnostic.get(0, { namespace = ns }) == 0)
local link = vim.env.HOME .. "/dangling-shell"
assert(vim.uv.fs_symlink(link .. "-missing", link))
vim.cmd.file(link .. "/script.sh")
local original_notify, warning = vim.notify
vim.notify = function(message)
  warning = message
end
vim.cmd.AzaleaLint()
vim.notify = original_notify
assert(warning and warning:find(link, 1, true), "ShellCheck fell back to the host for a broken project path")
vim.cmd.file(vim.env.HOME .. "/script.sh")
options.toolchains.shellcheck = nil
if vim.fn.executable("shellcheck") == 1 then
  api.nvim_buf_set_lines(0, 0, -1, false, { "#!/bin/sh", "echo $1" })
  vim.cmd.AzaleaLint()
  assert(
    vim.wait(3000, function()
      local d = vim.diagnostic.get(0, { namespace = ns })[1]
      return d and d.message:find("Double quote", 1, true)
    end),
    "Real ShellCheck did not diagnose unquoted $1"
  )
  vim.cmd.bwipeout({ bang = true })
end
assert(vim.env.PATH == path)
dofile(vim.env.AZALEA_ROOT .. "/tests/language_snippets.lua")
