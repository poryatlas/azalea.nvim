-- Exercise the leading '#' and the filename transform through Blink's actual accept path.
local api, cmp = vim.api, require("blink.cmp")
local dir = vim.env.HOME .. "/include-dir"
vim.fn.mkdir(dir, "p")
vim.cmd.enew()
api.nvim_buf_set_name(0, dir .. "/my-file.hpp")
-- Keep the offline snippet test independent of any installed language servers.
vim.cmd("noautocmd setlocal filetype=cpp")
api.nvim_set_current_line("#guard")
local done = false
vim.keymap.set("i", "<F12>", function()
  cmp.show({ providers = { "snippets" } })
  local selected
  vim.wait(3000, function()
    for index, item in ipairs(cmp.get_items()) do
      if item.label == "#guard" and item.source_id == "snippets" then
        selected = index
        return true
      end
    end
  end)
  if selected then
    cmp.accept({
      index = selected,
      force = true,
      callback = function()
        done = true
      end,
    })
    vim.wait(1000, function()
      return done
    end)
  end
end, { buffer = true })
api.nvim_feedkeys(vim.keycode("A<F12><Esc>"), "xt", false)
assert(done, "Could not accept #guard")
local lines = api.nvim_buf_get_lines(0, 0, -1, false)
assert(lines[1] == "#ifndef INCLUDE_INCLUDE_DIR_MY_FILE_HPP_", vim.inspect(lines))
assert(lines[2] == "#define INCLUDE_INCLUDE_DIR_MY_FILE_HPP_")
assert(lines[#lines]:match("^#endif"))
vim.cmd.bwipeout({ bang = true })
