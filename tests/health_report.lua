-- Neovim 0.13 finishes :checkhealth asynchronously. Both 0.12 and 0.13 mark
-- the report nomodifiable and set its filetype after writing all results.
return function()
  local start = vim.uv.hrtime()
  local function elapsed()
    return (vim.uv.hrtime() - start) / 1e6
  end
  vim.cmd("silent checkhealth azalea")
  local buf = vim.api.nvim_get_current_buf()
  local remaining = math.max(0, math.floor(5000 - elapsed()))
  -- Extend :silent through the final progress message, without :silent!.
  local ready = vim._with({ silent = true }, function()
    return vim.wait(remaining, function()
      return vim.bo[buf].filetype == "checkhealth" and not vim.bo[buf].modifiable
    end, 5)
  end)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local text = table.concat(lines, "\n")
  local ms = elapsed()
  assert(ready and ms <= 5000, ("checkhealth did not finish within 5000ms (%.1fms)\n%s"):format(ms, text))
  assert(vim.api.nvim_get_current_buf() == buf and not text:find("Failed to run healthcheck", 1, true), text)
  return lines
end
