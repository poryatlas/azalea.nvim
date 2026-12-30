-- Store only the search parameters, never a result set or a command.
local M = {}
local history = {}
local tools = require("azalea.core.toolchains")
local resolve = require("azalea.core.root").resolve
local fn = vim.fn

local function remember(item)
  if item.query == "" then
    return
  end
  local list = history[item.root] or {}
  history[item.root] = list
  for i, previous in ipairs(list) do
    if vim.deep_equal(item, previous) then
      table.remove(list, i)
      break
    end
  end
  table.insert(list, 1, item)
  list[31] = nil
end

local function describe(item)
  local parts = { vim.fs.relpath(item.root, item.dir) or item.dir }
  if item.patterns then
    parts[#parts + 1] = item.patterns
  end
  for _, flag in ipairs({ "hidden", "ignored", "follow" }) do
    if item[flag] then
      parts[#parts + 1] = flag
    end
  end
  return fn.strtrans(table.concat(parts, "  "))
end

-- Share ripgrep's matching and traversal rules between both frontends. A
-- positive -g would override ignore files. A custom type respects them, but
-- also matches hidden names, so exclude those unless explicitly requested.
local function flags(item)
  local args = { "--no-config", "--smart-case", "--glob=!.git" }
  if item.literal then
    table.insert(args, "--fixed-strings")
  end
  if item.query:find("\n", 1, true) then
    table.insert(args, "--multiline")
  end
  if item.hidden then
    table.insert(args, "--hidden")
  elseif item.patterns then
    table.insert(args, "--glob=!.*")
  end
  if item.ignored then
    table.insert(args, "--no-ignore")
  end
  if item.follow then
    table.insert(args, "--follow")
  end
  if item.patterns then
    for pattern in item.patterns:gmatch("%S+") do
      table.insert(args, "--type-add=azalea:" .. pattern)
    end
    table.insert(args, "--type=azalea")
  end
  return args
end

local function available(dir)
  if fn.isdirectory(dir) == 1 then
    return true
  end
  vim.notify("Search directory unavailable: " .. fn.strtrans(dir), vim.log.levels.WARN)
end

function M.replace(item)
  local root = item and item.root or resolve()
  local dir = item and item.dir or root
  if not available(dir) then
    return
  end
  local rg = tools.resolve("rg", { root = root })
  if rg.status ~= "ok" then
    return vim.notify(rg.error, vim.log.levels.ERROR)
  end
  -- Keep the selected directory as the base for both the panel and async
  -- writes. Passing it via the Paths input would tokenize special filenames.
  return require("grug-far").open({
    azaleaRoot = dir,
    engines = { ripgrep = { path = rg.path } },
    enabledEngines = { "ripgrep" },
    startInInsertMode = false,
    windowCreationCommand = "vsplit | lcd " .. fn.fnameescape(dir),
    prefills = item and { search = item.query, flags = table.concat(flags(item), " ") } or nil,
    minSearchChars = item and 1 or nil,
    history = item and { autoSave = { enabled = false } } or nil,
  })
end

local function run(item)
  if not available(item.dir) then
    return
  end
  local cmd = {}
  for _, name in ipairs({ "fzf", "rg" }) do
    local tool = tools.resolve(name, { root = item.root })
    if tool.status ~= "ok" then
      return vim.notify(tool.error, vim.log.levels.ERROR)
    end
    cmd[name] = tool.path
  end
  local function current(opts)
    return vim.tbl_extend("force", item, { query = opts.last_query or item.query })
  end
  local function toggle(key)
    return {
      reuse = false,
      fn = function(_, opts)
        local next_item = current(opts)
        next_item[key] = not item[key]
        run(next_item)
      end,
    }
  end
  local function directory(_, opts)
    local next_item = current(opts)
    local file = vim.api.nvim_buf_get_name(0)
    if item.dir ~= item.root then
      next_item.dir = item.root
    elseif vim.bo.buftype == "" and file ~= "" then
      next_item.dir = vim.fs.dirname(file)
    else
      vim.notify("Open a file to search its directory", vim.log.levels.INFO)
    end
    run(next_item)
  end
  local function types(_, opts)
    local next_item = current(opts)
    vim.ui.input({
      prompt = "File patterns (*.cpp *.hpp, empty for all): ",
      default = item.patterns or "",
    }, function(value)
      if value then
        value = vim.trim(value):gsub("%s+", " ")
        if value:find("[^%w%.%_%-%+%*%? ]") then
          vim.notify("Use space-separated filename patterns, e.g. *.cpp *.hpp", vim.log.levels.WARN)
        else
          next_item.patterns = value ~= "" and value or nil
        end
      end
      run(next_item)
    end)
  end
  local filters = {
    ["alt-r"] = toggle("literal"),
    ["alt-h"] = toggle("hidden"),
    ["alt-i"] = toggle("ignored"),
    ["alt-f"] = toggle("follow"),
    ["alt-d"] = directory,
    ["alt-t"] = types,
  }
  local actions = vim.tbl_extend("force", filters, {
    -- A second fzf filter would replace the ripgrep query in last_query.
    ["ctrl-g"] = false,
    ["enter"] = function(selected, opts)
      require("fzf-lua.actions").file_edit({ selected[1] }, opts)
    end,
    ["alt-x"] = function(_, opts)
      M.replace(current(opts))
    end,
  })
  local args = vim.tbl_map(fn.shellescape, flags(item))
  local header = "Alt: d dir  t types  h hidden  i ignored  f follow  r mode  x replace  q quickfix"
  if vim.o.columns < 110 then
    header = "Alt: d dir  t types  r mode  f follow\nh hidden  i ignored  x replace  q quickfix"
  end
  return require("fzf-lua").live_grep({
    azalea = true,
    cwd = item.dir,
    fzf_bin = cmd.fzf,
    git_icons = false,
    cmd = fn.shellescape(cmd.rg) .. " --vimgrep --color=always --max-columns=4096 " .. table.concat(args, " ") .. " -e",
    search = item.query,
    no_esc = true,
    rg_glob = false,
    prompt = item.literal and "Literal> " or "Regex> ",
    headers = false,
    keymap = { fzf = { ["ctrl-g"] = "ignore" } },
    -- A visual selection may span lines. With newline-delimited output
    -- fzf-lua treats the second query line as the action key.
    fzf_opts = { ["--print0"] = true, ["--header"] = header .. "\n" .. describe(item) },
    actions = actions,
    fn_selected = function(selected, opts)
      -- Reopening the picker to change a filter continues the same search.
      if not filters[selected[1]] then
        remember(current(opts))
      end
      return require("fzf-lua.actions").act(selected, opts)
    end,
  })
end

function M.open(query, literal, root, dir)
  root = root or resolve()
  return run({
    root = root,
    dir = dir or root,
    query = query or "",
    literal = literal == true,
    hidden = false,
    ignored = false,
    follow = false,
  })
end

function M.directory(path, root)
  return M.open("", false, root or vim.fs.root(path, ".git") or path, path)
end

function M.resume()
  local items = history[resolve()]
  if not items then
    return vim.notify("No searches in this project yet", vim.log.levels.INFO)
  end
  vim.ui.select(items, {
    prompt = "Project searches",
    format_item = function(item)
      return (item.literal and "Literal  " or "Regex    ") .. fn.strtrans(item.query) .. "  " .. describe(item)
    end,
  }, function(item)
    if item then
      run(item)
    end
  end)
end

function M.selection()
  local mode = fn.mode()
  local text = fn.getregion(fn.getpos("v"), fn.getpos("."), {
    type = mode,
    exclusive = vim.o.selection == "exclusive",
  })
  vim.cmd.normal({ args = { vim.keycode("<Esc>") }, bang = true })
  M.open(table.concat(text, "\n"), true)
end

return M
