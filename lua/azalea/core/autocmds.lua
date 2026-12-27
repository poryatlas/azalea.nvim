local M = {}

local function apply_colors(rgb)
  local scheme = require("azalea.config").options.colorscheme or "catppuccin-mocha"
  if scheme:match("^catppuccin") then
    if rgb then
      require("lazy").load({ plugins = { "catppuccin" } })
    else
      scheme = "default"
    end
  end
  if not pcall(vim.cmd.colorscheme, scheme) then
    vim.cmd.colorscheme("default")
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("AzaleaEditor", { clear = true })
  local confirmed
  local function refresh_colors()
    local rgb = vim.o.termguicolors
    if vim.g.azalea_provisioned == true and rgb ~= confirmed then
      confirmed = rgb
      apply_colors(rgb)
    end
  end
  -- Allow ColorScheme handlers (including Devon's semantic links) to run.
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    pattern = "catppuccin*",
    callback = function()
      vim.api.nvim_set_hl(0, "BlinkCmpMenuSelection", { link = "MiniStatuslineModeNormal" })
    end,
  })
  vim.api.nvim_create_autocmd("VimEnter", { group = group, nested = true, callback = refresh_colors })
  vim.api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = "termguicolors",
    nested = true,
    callback = refresh_colors,
  })
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(event)
      -- Reserve space before the first diagnostic or Git sign moves the text.
      local win = vim.wo[0][0]
      if
        vim.bo[event.buf].buftype == ""
        and event.file ~= ""
        and not event.file:find("://", 1, true)
        and win.signcolumn == "auto"
      then
        win.signcolumn = "yes"
      end
    end,
  })
  vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function(event)
      local flags = vim.b[event.buf]
      if not flags.azalea_largefile and not flags.azalea_plain_read then
        local highlight = vim.hl.hl_op or vim.hl.on_yank
        highlight()
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      vim.cmd("wincmd =")
    end,
  })
end

return M
