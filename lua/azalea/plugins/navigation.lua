local spec = require("azalea.lazy").spec
local root = require("azalea.core.root")
local tools = require("azalea.core.toolchains")

-- Flash v2.1.0 reads private search_match_lines/endcol symbols removed
-- in Neovim 0.13. Keep its cross-window search and wrap logic. A plain
-- function matcher would restrict :find() to the visible candidates.
local flash_matcher = setmetatable({}, {
  __call = function(_, win, state)
    local search = require("flash.search").new(win, state)
    local Pos = require("flash.search.pos")
    -- Override only this jump's matcher. searchpos() leaves the cursor at
    -- the start, so a nonmoving search can get the inclusive UTF-8 end.
    function search:_next(flags)
      local pattern = self.state.pattern.search
      local ok, first = pcall(vim.fn.searchpos, pattern, flags or "")
      if not ok or first[1] == 0 then
        return
      end
      local last = vim.fn.searchpos(pattern, "cnezW", first[1])
      if last[1] ~= 0 then
        return { win = self.win, pos = Pos({ first[1], first[2] - 1 }), end_pos = Pos({ last[1], last[2] - 1 }) }
      end
    end
    return search
  end,
})

local function resolve(name, dir)
  local tool = tools.resolve(name, { root = dir })
  if tool.status == "ok" then
    return tool.path
  end
  vim.notify(tool.error, vim.log.levels.ERROR)
end

local function symbols(opts)
  local fzf = require("fzf-lua")
  local buf = vim.api.nvim_get_current_buf()
  if #vim.lsp.get_clients({ bufnr = buf, method = "textDocument/documentSymbol" }) > 0 then
    return fzf.lsp_document_symbols(opts)
  end
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  if ok and parser then
    local valid, query = pcall(vim.treesitter.query.get, parser:lang(), "locals")
    if valid and query then
      return fzf.treesitter(opts)
    end
  end
  opts.prompt = "Symbols (buffer fallback)> "
  return fzf.blines(opts)
end

local function picker(method, binary, flags)
  return function()
    local dir = root.resolve()
    local fzf = resolve("fzf", dir)
    if not fzf then
      return
    end
    local opts = { azalea = true, cwd = dir, fzf_bin = fzf, git_icons = false }
    if binary then
      local path = resolve(binary, dir)
      if not path then
        return
      end
      opts.cmd = vim.fn.shellescape(path) .. " " .. flags
    end
    local run = method == "symbols" and symbols or require("fzf-lua")[method]
    return run(opts)
  end
end

local function configure_replace()
  -- GrugFar 1.6.80's internal probe interpolates the path in a shell and
  -- caches the first version globally. Keep argv and versions project-safe.
  local versions = {}
  package.loaded["grug-far.engine.ripgrep.getRgVersion"] = function(opts)
    local path = opts.engines.ripgrep.path
    if not versions[path] then
      local result = vim.system({ path, "--version" }, { text = true }):wait(2000)
      if result.code == 0 then
        versions[path] = result.stdout:match("^ripgrep%s+([%d.]+)")
      end
    end
    return versions[path]
  end
  -- Grug Far 1.6.80 keeps rg's filenames for asynchronous reads and writes.
  -- A window switch can change cwd between them. Make rg return absolute
  -- paths even when Paths is empty or the plugin relativizes an input.
  local engine = require("grug-far.engine.ripgrep")
  for _, action in ipairs({ "search", "replace" }) do
    local run = engine[action]
    engine[action] = function(params)
      local paths = params.inputs.paths
      if params.options.azaleaRoot and #paths <= 1 then
        -- The pinned parser drops single-character paths, including ".".
        params.inputs = vim.tbl_extend("force", params.inputs, { paths = paths == "/" and "//" or "./" .. paths })
      end
      return run(params)
    end
  end
  local utils = require("grug-far.utils")
  local normalize = utils.normalizePaths
  utils.normalizePaths = function(paths, context)
    local result = normalize(paths, context)
    local dir = context.options.azaleaRoot
    if dir then
      for i, path in ipairs(result) do
        if not vim.startswith(path, "/") then
          result[i] = vim.fs.joinpath(dir, path)
        end
      end
    end
    return result
  end
  vim.api.nvim_create_user_command("GrugFar", function()
    require("azalea.search").replace()
  end, { desc = "Replace in project" })
end

return {
  spec("fzf-lua", {
    lazy = true,
    config = function()
      -- Resume expands cwd before normalizing. An absolute path must stay
      -- literal even if it disappeared since the previous invocation.
      local libuv = require("fzf-lua.libuv")
      local expand = libuv.expand
      libuv.expand = function(path)
        if vim.startswith(path, "/") then
          return path
        end
        return expand(path)
      end
      -- The pinned provider silently drops a missing cwd or falls back to
      -- PATH for fzf. Check our bindings again on flag toggles and resume.
      local config = require("fzf-lua.config")
      local normalize = config.normalize_opts
      config.normalize_opts = function(opts, ...)
        if type(opts) == "table" and opts.azalea then
          if opts.cwd and vim.fn.isdirectory(opts.cwd) == 0 then
            vim.notify("Project directory unavailable: " .. opts.cwd, vim.log.levels.ERROR)
            return
          end
          if vim.fn.executable(opts.fzf_bin) == 0 then
            vim.notify("fzf executable unavailable: " .. opts.fzf_bin, vim.log.levels.ERROR)
            return
          end
        end
        -- Keep a tail call so the provider can identify its caller for reload.
        return normalize(opts, ...)
      end
      -- The pinned POSIX backend probes the executable as argv, then builds
      -- a shell command from the same field. Quote only at that last boundary.
      local backend = require("fzf-lua.fzf")
      local run = backend.raw_fzf
      backend.raw_fzf = function(contents, args, opts)
        if opts and opts.fzf_bin and vim.startswith(opts.fzf_bin, "/") then
          opts.fzf_bin = vim.fn.shellescape(opts.fzf_bin)
        end
        return run(contents, args, opts)
      end
    end,
    init = function()
      local map = vim.keymap.set
      map(
        "n",
        "<leader>ff",
        picker("files", "fd", "--type f --hidden --exclude .git --color never"),
        { desc = "Find files" }
      )
      map("n", "<leader>fg", function()
        require("azalea.search").open()
      end, { desc = "Search text" })
      map("x", "<leader>fg", function()
        require("azalea.search").selection()
      end, { desc = "Search selection literally" })
      map("n", "<leader>fw", function()
        require("azalea.search").open(vim.fn.expand("<cword>"), true)
      end, { desc = "Search current word literally" })
      map("n", "<leader>fh", function()
        require("azalea.search").resume()
      end, { desc = "Project search history" })
      map("n", "<leader>fb", picker("buffers"), { desc = "Find buffers" })
      map("n", "<leader>fs", picker("symbols"), { desc = "Find document symbols" })
      map("n", "<leader>fj", picker("jumps"), { desc = "Find jumps" })
      map("n", "<leader>fm", picker("marks"), { desc = "Find marks" })
      map("n", "<leader>fo", picker("oldfiles"), { desc = "Find recent files" })
    end,
  }),
  spec("oil.nvim", {
    lazy = true,
    opts = { default_file_explorer = false },
    keys = require("azalea.config").options.features.oil and {
      {
        "-",
        function()
          require("oil").open()
        end,
        desc = "Open parent directory",
      },
    } or nil,
  }),
  spec("grug-far.nvim", {
    lazy = true,
    cmd = "GrugFar",
    config = configure_replace,
    init = function()
      for _, key in ipairs({ "<leader>fr", "<leader>sr" }) do
        vim.keymap.set("n", key, function()
          vim.cmd.GrugFar()
        end, { desc = "Replace in project" })
      end
    end,
  }),
  spec("flash.nvim", {
    lazy = true,
    opts = { modes = { char = { enabled = false }, search = { enabled = false } } },
    keys = {
      {
        "<leader>j",
        function()
          require("flash").jump({ matcher = vim.fn.has("nvim-0.13") == 1 and flash_matcher or nil })
        end,
        mode = "n",
        desc = "Jump to visible text",
      },
    },
  }),
}
