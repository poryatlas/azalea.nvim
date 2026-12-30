-- The parser suite runs with no language server or compiler on PATH.
local api, fn = vim.api, vim.fn
local file = "outline.cpp"
assert(fn.writefile({
  "namespace net {",
  "struct Server {",
  "  Server();",
  "  ~Server();",
  "  void listen(int fd);",
  "  void listen(double port);",
  "  int port_, next_;",
  "  using Count = unsigned;",
  "  enum class Mode { Idle, Ready };",
  "};",
  "}",
  "void net::Server::listen(int fd) { int local_only = 42; }",
  "int connections = 0;",
  "class Pending;",
  "struct Forward;",
  "enum class Status;",
  "union Storage;",
  "class ReadyClass {};",
  "union ReadyUnion { int value; };",
  "int (*callback)(int);",
  "struct Callbacks { int (*handler)(int); int (Server::*on_read)(int); };",
  "int (net::Server::*on_write)(int);",
  "int (*factory(int))(int);",
}, file) == 0)
vim.cmd.edit(file)
local buf = api.nvim_get_current_buf()
assert(vim.treesitter.highlighter.active[buf])

local function press(keys)
  api.nvim_feedkeys(vim.keycode(keys), "mx", false)
end

local function expect_row(text)
  local row
  assert(
    vim.wait(1500, function()
      for i, line in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
        if line:find(text, 1, true) then
          row = i
          return true
        end
      end
    end, 5),
    "Missing symbol " .. text
  )
  return row
end

press("<Space>co")
assert(vim.bo.filetype == "azalea_outline")
assert(expect_row("net") == 1 and expect_row("Server") == 2)
assert(expect_row("Server()") == 3 and expect_row("~Server()") == 4)
assert(expect_row("listen(int fd)") == 5 and expect_row("net::Server::listen") == 8)
local function hidden(label)
  return not table.concat(api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find(label, 1, true)
end
assert(hidden("port_") and hidden("Idle") and hidden("Count") and hidden("connections"))
assert(hidden("callback") and hidden("handler") and expect_row("factory(int)"))
assert(hidden("on_read") and hidden("on_write"))
api.nvim_win_set_cursor(0, { expect_row("listen(double port)"), 0 })
press("a")
assert(expect_row("next_") > expect_row("port_"))
assert(expect_row("Count") < expect_row("Idle") and expect_row("Ready") < expect_row("connections"))
assert(hidden("local_only") and vim.fn.getline("."):find("listen(double port)", 1, true))
assert(hidden("Pending") and hidden("Forward") and hidden("Status") and hidden("Storage"))
assert(expect_row("ReadyClass") < expect_row("ReadyUnion"))
assert(expect_row("callback") < expect_row("handler"))
assert(expect_row("on_read") < expect_row("on_write"))
press("a")
assert(vim.wait(1500, function()
  return hidden("next_")
end))
assert(vim.fn.getline("."):find("listen(double port)", 1, true))
api.nvim_win_set_cursor(0, { expect_row("listen(double port)"), 0 })
press("<CR>")
assert(api.nvim_get_current_buf() == buf and fn.line(".") == 6)
assert(fn.expand("<cword>") == "listen")
require("azalea.browser").close()

-- Keep large files readable without painting every member on the first pass.
vim.b.azalea_largefile = true
press("<Space>co")
expect_row("net::Server::listen")
assert(api.nvim_buf_line_count(0) == 6)
api.nvim_win_set_cursor(0, { 1, 0 })
press("l")
expect_row("~Server()")
press("q")
vim.cmd.bwipeout()
vim.cmd.enew()
