local M = {}

function M.setup()
  -- Retain native messages and per-window borders. ui2 is opt-in on 0.12.
  vim.o.mouse = ""
  vim.o.clipboard = ""
  vim.o.undofile = true
  vim.o.diffopt = "internal,filler,closeoff,indent-heuristic,inline:char,linematch:40"
  vim.o.sessionoptions = "buffers,curdir,folds,help,tabpages,winsize,winpos"
end

return M
