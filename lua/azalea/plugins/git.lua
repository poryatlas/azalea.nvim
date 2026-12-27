local spec = require("azalea.lazy").spec
local tools = require("azalea.core.toolchains")
local api = vim.api

-- Gitsigns captures its private process adapter before setup. Bind each job by its cwd,
-- even if the user has switched projects since that work was scheduled.
local function bind_jobs()
  local adapter = require("gitsigns.system")
  local system = adapter.system
  adapter.system = function(argv, opts, done)
    if argv[1] == "git" then
      local tool = tools.git(opts and opts.cwd)
      if tool.status ~= "ok" then
        vim.schedule(function()
          done({ code = 1, signal = 0, stderr = tool.error, stdout = "" })
        end)
        return
      end
      argv[1] = tool.path
    end
    return system(argv, opts, done)
  end
end

local function deferred(buf)
  return vim.b[buf].azalea_plain_read or vim.b[buf].azalea_largefile or vim.bo[buf].buftype ~= ""
end

local preview_hint = " Esc "

-- Observe Esc only while a preview is open. Keep native Esc and user maps intact.
local function watch_preview(buf)
  local cfg = api.nvim_win_get_config(0)
  if not cfg.win or vim.tbl_get(cfg, "footer", 1, 1) ~= preview_hint then
    return
  end
  local win = api.nvim_get_current_win()
  local ns = vim.on_key(function(key, typed)
    if key ~= "\27" and typed ~= "\27" then
      return
    end
    local current = api.nvim_get_current_win()
    if (current == cfg.win or current == win) and api.nvim_get_mode().mode == "n" then
      vim.schedule(function()
        -- Gitsigns sets the marker after BufWinEnter. Never close a lookalike.
        if api.nvim_win_is_valid(win) and vim.w[win].gitsigns_preview then
          api.nvim_win_close(win, true)
        end
      end)
    end
  end)
  -- CursorMoved may close the scratch buffer without firing WinClosed.
  api.nvim_buf_attach(buf, false, {
    on_detach = function()
      vim.on_key(nil, ns)
    end,
  })
end

local function on_attach(buf)
  if deferred(buf) then
    return false
  end
  local signs = require("gitsigns")
  local function map(lhs, fn, desc)
    vim.keymap.set("n", lhs, function()
      if not deferred(buf) then
        fn()
      end
    end, { buffer = buf, desc = desc })
  end
  for key, direction in pairs({ ["]c"] = "next", ["[c"] = "prev" }) do
    map(key, function()
      if vim.wo.diff then
        vim.cmd.normal({ key, bang = true })
      else
        signs.nav_hunk(direction)
      end
    end, "Go to " .. direction .. " change")
  end
  map("<leader>hs", signs.stage_hunk, "Stage hunk")
  map("<leader>hr", signs.reset_hunk, "Reset hunk")
  map("<leader>hp", signs.preview_hunk, "Preview hunk")
  map("<leader>hb", signs.blame_line, "Blame line")
end

local function bind_fugitive()
  local function update()
    local tool
    if vim.bo.buftype == "" and api.nvim_buf_get_name(0) ~= "" then
      -- On BufFilePost Fugitive can still cache the previous file's Git dir.
      -- Resolve ordinary files by their new path, including unconfigured repos.
      local project, err = tools.project()
      tool = not err and tools.resolve("git", { root = project })
    else
      local dir = vim.b.git_dir
      if not dir or dir == "" then
        dir = require("azalea.core.root").resolve()
      end
      tool = tools.git(dir)
    end
    -- A broken binding must never turn into Fugitive's bare git fallback.
    vim.g.fugitive_git_executable = { tool and tool.status == "ok" and tool.path or "/dev/null" }
  end
  update()
  api.nvim_create_autocmd({ "BufEnter", "BufFilePost", "DirChanged" }, {
    group = api.nvim_create_augroup("AzaleaGit", { clear = true }),
    callback = update,
  })
end

return {
  spec("gitsigns.nvim", {
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      bind_jobs()
      local signs = require("gitsigns")
      local config = {
        -- The pinned version only gates --eol (2.9) and --absolute-git-dir
        -- (2.13). Use the supported floor instead of probing a shared cwd.
        _git_version = "2.17.0",
        auto_attach = false,
        on_attach = on_attach,
        current_line_blame = false,
        preview_config = {
          border = require("azalea.ui.theme").border,
          row = 1,
          col = 0,
          footer = preview_hint,
          footer_pos = "right",
        },
        attach_to_untracked = false,
        max_file_length = require("azalea.config").options.largefile.max_lines - 1,
      }
      if vim.fn.executable("git") == 1 then
        signs.setup(config)
      else
        -- The pinned setup() rejects a missing bare "git" before checking
        -- any options. Configure only the hunk machinery in that case.
        -- The adapter above can still run an explicitly bound executable.
        require("gitsigns.config").build(config)
        api.nvim_create_augroup("gitsigns", { clear = true })
        require("gitsigns.highlight")
      end
      -- BufReadPost runs after the line-count gate. Do not inspect auxiliary
      -- buffers, files outside Git, or a reading buffer's contents.
      api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufFilePost", "BufWritePost", "BufWinEnter" }, {
        group = "AzaleaGit",
        callback = function(ev)
          local buf = ev.buf
          if ev.event == "BufWinEnter" and vim.bo[buf].buftype == "nofile" and vim.bo[buf].bufhidden == "wipe" then
            watch_preview(buf)
          end
          local path = api.nvim_buf_get_name(buf)
          if deferred(buf) then
            signs.detach(buf)
          elseif path ~= "" and vim.fs.root(path, ".git") and tools.git(vim.fs.dirname(path)).status == "ok" then
            signs.attach({ bufnr = buf, trigger = ev.event })
          end
        end,
      })
    end,
  }),
  spec("vim-fugitive", { lazy = false, init = bind_fugitive }),
}
