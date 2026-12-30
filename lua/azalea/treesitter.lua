local api, fn, ts = vim.api, vim.fn, vim.treesitter
local M = {
  base = fn.stdpath("data") .. "/azalea-parsers",
  languages = { "c", "cpp" },
  groups = { "highlights", "folds", "injections", "indents", "locals", "textobjects" },
}

function M.pins(lock)
  local system = vim.uv.os_uname()
  return {
    system = system.sysname,
    machine = system.machine,
    queries = lock["nvim-treesitter"].commit,
    objects = lock["nvim-treesitter-textobjects"].commit,
  }
end

function M.compatible(abi)
  return abi >= ts.minimum_language_version and abi <= ts.language_version
end

function M.digest(dir)
  local sums = {}
  local function add(file)
    local handle = assert(io.open(dir .. "/" .. file, "rb"))
    local data = handle:read("*a")
    handle:close()
    sums[#sums + 1] = fn.sha256(data)
  end
  for _, lang in ipairs(M.languages) do
    add("parser/" .. lang .. ".so")
    for _, group in ipairs(M.groups) do
      add("queries/" .. lang .. "/" .. group .. ".scm")
    end
  end
  return fn.sha256(table.concat(sums))
end

local function inspect()
  local path = M.base .. "/current.json"
  if not vim.uv.fs_lstat(path) then
    return
  end
  local record = vim.json.decode(table.concat(fn.readfile(path), "\n"))
  assert(record.name:match("^set%.%w%w%w%w%w%w$"), "Invalid parser generation")
  local dir = M.base .. "/" .. record.name
  local lock = vim.json.decode(table.concat(fn.readfile(fn.stdpath("config") .. "/lazy-lock.json"), "\n"))
  assert(vim.deep_equal(M.pins(lock), record.pins), "Parser platform or query revision changed")
  for _, lang in ipairs(M.languages) do
    local pin = require("nvim-treesitter.parsers")[lang].install_info.revision
    assert(record[lang].revision == pin, "Unexpected " .. lang .. " grammar revision")
    assert(M.compatible(record[lang].abi), "Incompatible " .. lang .. " parser ABI")
  end
  assert(M.digest(dir) == record.digest, "Parser or query digest mismatch")
  return dir, record
end

local active
local hint = "Run nvim -u NONE -i NONE -l scripts/parsers.lua from the checkout, then restart Neovim."
function M.health()
  local health = vim.health
  health.start("C/C++ Tree-sitter")
  local ok, dir, record = pcall(inspect)
  if not ok then
    health.warn(tostring(dir) .. ". " .. hint)
  elseif not dir then
    health.info("No staged parsers. " .. hint)
  elseif active ~= dir then
    health.warn("Parser generation changed. Restart Neovim.")
  else
    for _, lang in ipairs(M.languages) do
      health.ok(("%s parser ABI %d and queries verified (%s)"):format(lang, record[lang].abi, record[lang].revision))
    end
  end
end

-- An expression fold visits every line even when every fold is open. At
-- generated-source sizes the parser can also stall input after first paint.
-- FileType may run before the line-based BufReadPost check.
local function defer(buf)
  local lines = api.nvim_buf_line_count(buf)
  if lines < 100000 and api.nvim_buf_get_offset(buf, lines) < 8 * 1024 * 1024 then
    return false
  end
  return vim.b[buf].azalea_largefile or lines >= require("azalea.config").options.largefile.max_lines
end

local expr = "v:lua.vim.treesitter.foldexpr()"
local text = "v:lua.require'azalea.folds'.text()"

local function folds(buf, previous)
  local deferred = vim.b[buf].azalea_defer_treesitter
  for _, win in ipairs(fn.win_findbuf(buf)) do
    local opts = vim.wo[win][0]
    local method = opts.foldmethod
    -- :edit can reuse a window after the file grew or shrank.
    local replace = previous and not deferred and method == "indent"
      or deferred and method == "expr" and opts.foldexpr == expr
    if not opts.diff and (method == "manual" or replace) then
      opts.foldlevel = 99
      if deferred then
        opts.foldmethod = "indent"
        if opts.foldtext == text then
          opts.foldtext = "foldtext()"
        end
      else
        opts.foldexpr = expr
        if opts.foldtext == "foldtext()" then
          opts.foldtext = text
        end
        opts.foldmethod = "expr"
      end
    end
  end
end

local function start(ev)
  local buf, lang = ev.buf, ev.match
  if vim.b[buf].azalea_plain_read or vim.bo[buf].buftype ~= "" then
    return
  end
  assert(ts.language.add(lang, { path = active .. "/parser/" .. lang .. ".so" }))
  local previous = vim.b[buf].azalea_defer_treesitter
  local deferred = defer(buf)
  vim.b[buf].azalea_defer_treesitter = deferred
  if deferred then
    ts.stop(buf)
  else
    ts.start(buf, lang)
  end
  folds(buf, previous)
  for suffix, kind in pairs({ f = "function", c = "class", a = "parameter" }) do
    for prefix, part in pairs({ a = "outer", i = "inner" }) do
      local capture = "@" .. kind .. "." .. part
      vim.keymap.set({ "x", "o" }, prefix .. suffix, function()
        require("nvim-treesitter-textobjects.select").select_textobject(capture, "textobjects")
      end, { buffer = buf, desc = "Select " .. capture })
    end
  end
end

function M.setup()
  -- Mount only the verified C/C++ runtime before the first FileType. A C
  -- injection in Markdown can otherwise cache Neovim's bundled C grammar.
  local ok, dir = pcall(inspect)
  if not ok then
    vim.notify(tostring(dir) .. ". " .. hint, vim.log.levels.WARN)
    return
  end
  if not dir then
    return
  end
  active = dir
  vim.opt.runtimepath:prepend(active)
  local group = api.nvim_create_augroup("AzaleaSyntax", { clear = true })
  api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = M.languages,
    callback = function(ev)
      local ok, err = pcall(start, ev)
      if not ok then
        vim.notify(tostring(err) .. ". " .. hint, vim.log.levels.WARN)
      end
    end,
  })
  -- A background buffer can receive FileType before it has any window.
  api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      if
        vim.list_contains(M.languages, vim.bo[ev.buf].filetype)
        and not vim.b[ev.buf].azalea_plain_read
        and (ts.highlighter.active[ev.buf] or vim.b[ev.buf].azalea_defer_treesitter)
      then
        -- Syntax files have finished loading now. Bound the native
        -- ccomment search on jumps far from the last view.
        if vim.b[ev.buf].azalea_defer_treesitter and vim.bo[ev.buf].syntax == vim.bo[ev.buf].filetype then
          api.nvim_buf_call(ev.buf, function()
            vim.cmd("syntax sync maxlines=300")
          end)
        end
        folds(ev.buf)
      end
    end,
  })
end

return M
