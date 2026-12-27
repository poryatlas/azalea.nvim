local spec = require("azalea.lazy").spec
local tools = require("azalea.core.toolchains")
local api = vim.api

local function git_for(dir)
  local projects = require("azalea.config").options.projects
  dir = dir and vim.uv.fs_realpath(dir)
  while dir and not projects[dir] do
    local parent = vim.fs.dirname(dir)
    if dir == parent then
      dir = nil
      break
    end
    dir = parent
  end
  return tools.resolve("git", { root = dir })
end

-- Gitsigns captures its private process adapter before setup, and hardcodes
-- "git" in both its version probe and hunk jobs. Bind each job by its cwd,
-- even if the user has switched projects since that work was scheduled.
local function bind_jobs()
  local adapter = require("gitsigns.system")
  local system = adapter.system
  adapter.system = function(argv, opts, done)
    if argv[1] == "git" then
      local dir = opts and opts.cwd or vim.uv.cwd()
      local tool = git_for(dir)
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
    local dir = tools.project() or vim.b.git_dir
    if not dir or dir == "" then
      dir = require("azalea.core.root").resolve()
    end
    local tool = git_for(dir)
    -- A broken binding must never turn into Fugitive's bare git fallback.
    vim.g.fugitive_git_executable = { tool.status == "ok" and tool.path or "/dev/null" }
  end
  update()
  api.nvim_create_autocmd({ "BufEnter", "DirChanged" }, {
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
        auto_attach = false,
        on_attach = on_attach,
        current_line_blame = false,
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
          local path = api.nvim_buf_get_name(buf)
          if deferred(buf) then
            signs.detach(buf)
          elseif path ~= "" and vim.fs.root(path, ".git") and git_for(vim.fs.dirname(path)).status == "ok" then
            signs.attach({ bufnr = buf, trigger = ev.event })
          end
        end,
      })
    end,
  }),
  spec("vim-fugitive", { lazy = false, init = bind_fugitive }),
}
