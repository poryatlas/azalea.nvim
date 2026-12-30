if vim.fn.has("nvim-0.12") == 0 then
  vim.notify("Azalea requires Neovim >= 0.12.0", vim.log.levels.ERROR)
  return
end

vim.g.mapleader = " "
vim.g.maplocalleader = "\\"
require("azalea.config").load()
require("azalea.core").setup()
require("azalea.browser").setup()
local provisioned = require("azalea.lazy").setup()
if provisioned then
  require("azalea.ui").setup()
  require("azalea.relations").setup()
  require("azalea.reading").setup()
end
