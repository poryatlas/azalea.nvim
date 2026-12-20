local api = vim.api
local fixture = dofile(vim.env.AZALEA_ROOT .. "/tests/fixtures/standalone_console.lua")

local function keys(sequence)
  api.nvim_feedkeys(api.nvim_replace_termcodes(sequence, true, false, true), "mx", false)
end

local function completion(label, expected)
  local origin = api.nvim_get_current_win()
  local count, result, focus = 0
  local function done(value)
    count, result, focus = count + 1, value, api.nvim_get_current_win()
  end
  return done,
    function(handle)
      assert(
        vim.wait(1000, function()
          return count > 0
        end),
        label .. " timed out"
      )
      handle:cancel()
      vim.wait(10, function()
        return false
      end, 1)
      assert(count == 1 and result == expected, label .. " returned " .. vim.inspect({ count, result }))
      assert(not handle:is_open() and focus == origin and api.nvim_get_current_win() == origin, label .. " lost focus")
      assert(vim.v.errmsg == "", vim.v.errmsg)
    end
end

local owner = api.nvim_open_win(0, false, { split = "right" })
local done, check = completion("owner closed", nil)
local prompt = require("devon").prompt({ owner_win = owner }, done)
api.nvim_win_close(owner, true)
check(prompt)

local client = fixture.open()
api.nvim_set_current_win(assert(client.windows.detail))
for _, case in ipairs({
  { "Linux<CR>", "Linux" },
  { "<CR>", "" },
  { "abc<Esc>" },
  { "xyz<C-c>" },
  { "cancel" },
  { "live" },
}) do
  local action = case[1]
  local finish, verify = completion(action, case[2])
  local handle = client:filter(finish)
  assert(vim.bo.filetype == "devon_prompt")
  if action == "cancel" then
    handle:cancel()
  elseif action == "live" then
    api.nvim_buf_set_lines(0, 0, -1, true, { "lin" })
    api.nvim_exec_autocmds("TextChangedI", { buffer = 0 })
    assert(
      vim.wait(1000, function()
        return client.table:get("linux") ~= nil and not client.table:get("mac")
      end),
      "filter did not refresh the table"
    )
    handle:cancel()
  else
    -- Headless startinsert takes effect after the first normal command.
    vim.keymap.set("n", "<F13>", function() end, { buffer = 0 })
    keys("<F13>" .. action)
    if handle:is_open() then
      api.nvim_exec_autocmds("SafeState", { buffer = 0 })
    end
  end
  verify(handle)
  assert(client.table:get("linux") and (client.table:get("mac") == nil) == (case[2] == "Linux"))
end

for _, action in ipairs({ "<CR>", "l<CR>", "l<Esc>", "cancel", "disappear" }) do
  local finish, verify = completion("confirm " .. action, action == "l<CR>")
  local handle = client:confirm("linux", finish)
  if action == "disappear" then
    keys("l")
    client.table:render({ client.rows[2] })
  elseif action == "cancel" then
    handle:cancel()
  else
    keys(action)
  end
  verify(handle)
end
client:destroy()
assert(not vim.fn.execute("messages"):find("E565", 1, true), "filter updated the table under textlock")
