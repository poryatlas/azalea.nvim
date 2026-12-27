local spec = require("azalea.lazy").spec

return {
  spec("nvim-treesitter", {
    lazy = false,
    config = function()
      require("azalea.treesitter").setup()
    end,
  }),
  spec("nvim-treesitter-textobjects", { lazy = true, opts = {} }),
}
