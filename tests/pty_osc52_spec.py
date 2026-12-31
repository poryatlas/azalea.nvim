"""Exercise the real TUI directly and through an isolated tmux server."""
import base64
from contextlib import contextmanager
import fcntl
import json
import os
from pathlib import Path
import pty
import re
import select
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time

ROOT = Path(__file__).resolve().parents[1]
OSC52 = re.compile(rb"\x1b\]52;([^;]*);([^\x1b\x07]*)(?:\x1b\\|\x07)")
ANSI_TOKEN = re.compile(
    r"\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|"
    r"\x1bP[^\x1b]*\x1b\\|\x1b[ -/]*[@-~]|[\x00-\x1f\x7f]|[^\x00-\x1f\x7f]+"
)
WELCOME_SHORTCUTS = ("Find files", "Search text", "Project tree", "Show shortcuts")
WELCOME_COMMON_GROUPS = {"Petal", "Title", "Version", "Key", "Action"}
WELCOME_SCENE_GROUPS = {"Logo", "TreeLeaf", "TreeTrunk", "WellRim", "WellWall", "Horizon"}
DRIVER = r"""
local api = vim.api
local serial = 0
local welcome_resize

local function welcome_extmarks()
  local ns = api.nvim_get_namespaces().AzaleaWelcome
  local marks = ns and api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true }) or {}
  local details = marks[1] and marks[1][4] or {}
  local virtual = details.virt_lines or {}
  local groups, lines, widths, logo_widths = {}, {}, {}, {}
  for i, virtual_line in ipairs(virtual) do
    local chunks = {}
    for _, chunk in ipairs(virtual_line) do
      local group = chunk[2]
      chunks[#chunks + 1] = chunk[1]
      if group then groups[group] = (groups[group] or 0) + 1 end
      if group == "AzaleaWelcomeLogo" then
        logo_widths[#logo_widths + 1] = vim.fn.strdisplaywidth(chunk[1])
      end
    end
    lines[i] = table.concat(chunks)
    widths[i] = vim.fn.strdisplaywidth(lines[i])
  end
  return { count = #marks, virt_lines = #virtual, leftcol = details.virt_lines_leftcol == true,
    groups = groups, text = table.concat(lines, "\n"), widths = widths, logo_widths = logo_widths }
end

function az_report(ui)
  local report = { ui = ui, mouse = vim.o.mouse, clipboard = vim.o.clipboard, errors = vim.v.errmsg,
    lines = api.nvim_buf_get_lines(0, 0, -1, false), provisioned = vim.g.azalea_provisioned,
    term = vim.env.TERM, tmux = vim.env.TMUX ~= nil,
    welcome = vim.b.azalea_welcome == nil and vim.NIL or vim.b.azalea_welcome,
    welcome_extmarks = welcome_extmarks(), modified = vim.bo.modified,
    window = { width = api.nvim_win_get_width(0), height = api.nvim_win_get_height(0) } }
  local file = vim.env.HOME .. "/report" .. serial
  vim.fn.writefile({vim.json.encode(report)}, file .. ".tmp")
  assert(vim.uv.fs_rename(file .. ".tmp", file))
  serial = serial + 1
end
local function report_size()
  az_report({ rows = vim.o.lines, columns = vim.o.columns })
end

local function report_statusline()
  vim.cmd("redraw!")
  local row = vim.o.lines - vim.o.cmdheight
  local cells = {}
  for col = 1, vim.o.columns do
    cells[col] = vim.fn.screenstring(row, col)
  end
  local function background(name)
    return api.nvim_get_hl(0, { name = "AzaleaStatus" .. name, link = false, create = false }).ctermbg
  end
  az_report({ rows = vim.o.lines, columns = vim.o.columns, row = row, text = table.concat(cells),
    scheme = vim.g.colors_name, rgb = vim.o.termguicolors, background = vim.o.background,
    colors = { panel = background("Base"), alternate = background("PanelAlt"), mode = background("ModeNormal") } })
end

api.nvim_create_autocmd("VimEnter", {once = true, callback = vim.schedule_wrap(function()
  assert(vim.v.vim_did_enter == 1)
  if vim.g.azalea_pty_statusline then
    report_statusline()
    return
  end
  if vim.b.azalea_welcome then
    welcome_resize = api.nvim_create_autocmd("VimResized", {
      callback = vim.schedule_wrap(report_size),
    })
    api.nvim_create_autocmd("InsertLeave", {
      once = true, callback = vim.schedule_wrap(function() az_report() end),
    })
  end
  report_size()
end)})

local console, original, detail
local function snapshot(event)
  local layout = console.layout
  local hidden = 0
  for _, binding in ipairs(console.rebinds) do
    if binding.name == "tree" and binding.winid == nil then hidden = hidden + 1 end
  end
  local tree = layout:winid("tree")
  az_report({
    event = event, orientation = layout:orientation(), columns = vim.o.columns,
    tree = tree or false, hidden = hidden, focused = layout:winid("detail") == api.nvim_get_current_win(),
    rebound = tree == console.windows.tree and layout:winid("detail") == console.windows.detail,
    prompt = vim.bo.filetype == "devon_prompt", mode = vim.fn.mode(),
    detail = api.nvim_get_current_buf() == detail, count = #api.nvim_list_wins(),
  })
end

function az_layout()
  api.nvim_del_autocmd(welcome_resize)
  original = api.nvim_get_current_win()
  console = dofile(vim.env.AZALEA_ROOT .. "/tests/fixtures/standalone_console.lua").open()
  assert(console.layout:pane("detail"):focus())
  detail = api.nvim_get_current_buf()
  console.layout:on("orientation", vim.schedule_wrap(function() snapshot("resize") end))
  snapshot("layout")
end

function az_filter()
  api.nvim_create_autocmd("InsertEnter", {
    once = true, callback = vim.schedule_wrap(function() snapshot("filter") end),
  })
  local prompt = console:filter(function(value)
    snapshot("submitted:" .. tostring(value))
  end)
  prompt:on("change", function(value)
    if value == "az" or value == "azal" then snapshot("typed") end
  end)
end

function az_close()
  console:destroy()
  vim.schedule(function()
    vim.cmd("redraw!")
    local stray = false
    for row = 1, vim.o.lines do
      for col = 1, vim.o.columns do
        local ch = vim.fn.screenstring(row, col)
        if ch == "╭" or ch == "╮" or ch == "╰" or ch == "╯" then stray = true end
      end
    end
    az_report({ event = "destroyed", original = vim.deep_equal(api.nvim_list_wins(), {original}),
      stray = stray, messages = vim.fn.execute("messages") })
  end)
end

function az_terminal()
  assert(require("azalea.ui").initialized)
  -- Make the host's <leader>tt start a real, quiet job that echoes any leaked input.
  vim.o.shell = vim.fn.exepath("cat")
  local win, buf, job
  local results = {}
  local function report(event)
    az_report({
      event = event, mode = vim.fn.mode(1), results = results,
      status = vim.api.nvim_eval_statusline(MiniStatusline.active(), {}).str,
      origin = api.nvim_get_current_win() == win and api.nvim_get_current_buf() == buf,
      prompt = vim.bo.filetype == "devon_prompt", alive = vim.fn.jobwait({job}, 0)[1] == -1,
    })
  end
  local function open_prompt()
    assert(vim.fn.mode(1) == "t")
    local handle
    handle = require("devon").prompt({ default = "az" }, function(value)
      results[#results + 1] = value == nil and vim.NIL or value
      assert(not handle:is_open())
      report("closed")
    end)
    handle:on("change", function(text)
      if text == "azdraft" then report("typing") end
    end)
  end
  api.nvim_create_autocmd("TermEnter", { callback = vim.schedule_wrap(function()
    if not buf then
      win, buf, job = api.nvim_get_current_win(), api.nvim_get_current_buf(), vim.b.terminal_job_id
      vim.keymap.set("t", "<C-g>", open_prompt, { buffer = buf })
    end
    report("terminal")
  end) })
  function az_settled()
    report("settled")
  end
end
"""


def resize(fd, rows, cols):
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))


@contextmanager
def terminal(home, command, env, tmux):
    server = ["tmux", "-S", str(home / "mux")]
    if tmux:
        conf = home / "tmux.conf"
        conf.write_text("set -s set-clipboard on\nset -g default-terminal tmux-256color\n"
                        "set -as terminal-features ',xterm*:clipboard'\nset -g status off\n")
        command = [*server, "-f", str(conf), "new-session", *command]
    pid, fd = pty.fork()
    if not pid:
        try:
            os.chdir(home)
            resize(0, 32, 120)
            env["SSH_TTY"] = os.ttyname(0)
            os.execvpe(command[0], command, env)
        finally:
            os._exit(127)
    exited = False
    try:
        try:
            yield fd
        finally:
            # Let Neovim finish writing state before removing the temporary
            # home, even when a regression assertion fails with a live job.
            os.write(fd, b":qa!\r")
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                child, status = os.waitpid(pid, os.WNOHANG)
                if child:
                    exited = True
                    break
                time.sleep(0.02)
        assert exited, "TUI did not exit"
        assert status == 0, f"TUI exit status {status}"
    finally:
        os.close(fd)
        if not exited:
            if tmux:
                subprocess.run([*server, "kill-server"], env=env, stderr=subprocess.DEVNULL, timeout=5)
            if os.waitpid(pid, os.WNOHANG)[0] == 0:
                os.kill(pid, signal.SIGKILL)
                os.waitpid(pid, 0)


def assert_welcome(state, layout, *, lines, modified):
    assert state["modified"] == modified and state["lines"] == lines, state
    extmarks = state["welcome_extmarks"]
    if layout == "hidden":
        assert state["welcome"] is None and extmarks["count"] == extmarks["virt_lines"] == 0, state
        return

    assert state["welcome"] is True and extmarks["count"] == 1 and extmarks["leftcol"], state
    groups = WELCOME_COMMON_GROUPS | ({"Rule"} if layout == "compact" else WELCOME_SCENE_GROUPS)
    actual = extmarks["groups"]
    assert {"AzaleaWelcome" + group for group in groups} <= actual.keys(), state
    assert actual["AzaleaWelcomeKey"] == actual["AzaleaWelcomeAction"] == 4, state
    assert all(label in extmarks["text"] for label in ("Azalea.nvim", *WELCOME_SHORTCUTS)), state
    width, height = state["window"]["width"], state["window"]["height"]
    assert extmarks["virt_lines"] == height - 1, state
    if layout == "large":
        block_width, block_height, nonempty = 98, 22, 20
        assert extmarks["logo_widths"] == [47] * 5, state
    elif layout == "standard":
        block_width, block_height, nonempty = 52, 14, 12
        assert extmarks["logo_widths"] == [23] * 3, state
    else:
        assert not {"AzaleaWelcomeLogo", "AzaleaWelcomeHorizon"} & actual.keys(), state
        block_width, block_height, nonempty = 34, 7, 6
    widths = extmarks["widths"]
    occupied = [i for i, row_width in enumerate(widths) if row_width]
    top = (height - 1 - block_height) // 2
    assert len(occupied) == nonempty and occupied[0] == top and occupied[-1] == top + block_height - 1, state
    assert all(widths[i] == (width - block_width) // 2 + block_width for i in occupied), state


def assert_welcome_size(state, rows, columns, expected_layout):
    assert state["ui"] == {"rows": rows, "columns": columns}, state
    width, height = state["window"]["width"], state["window"]["height"]
    if width >= 106 and height >= 30:
        layout = "large"
    elif width >= 56 and height >= 19:
        layout = "standard"
    elif width >= 36 and height >= 12:
        layout = "compact"
    else:
        layout = "hidden"
    assert layout == expected_layout, state
    assert_welcome(state, layout, lines=[""], modified=False)


def exercise(home, fd, tmux):
    output = bytearray()
    cases = [
        (b"ggyyGp", ["abcdef", "xyz123", "END", "abcdef"], None),
        (b'gg0vl"+y', None, b"ab"),
        (b'3G0vl"*y', None, b"EN"),
        (b'3G$"+p', ["abcdef", "xyz123", "ENDab", "abcdef"], None),
        (b'G$"*p', ["abcdef", "xyz123", "ENDab", "abcdefEN"], None),
        (b'gg"+yy', None, b"abcdef\n"),
        (b'G"+p', ["abcdef", "xyz123", "ENDab", "abcdefEN", "abcdef"], None),
        (b'gg0\x16jl"+y', None, b"ab\nxy\n"),
        (b'gg0"+p', ["aabbcdef", "xxyyz123", "ENDab", "abcdefEN", "abcdef"], None),
    ]
    copies = []
    serial = 0

    def step(keys):
        nonlocal serial
        if isinstance(keys, tuple):
            resize(fd, *keys)
        elif keys:
            os.write(fd, keys)
        report = home / f"report{serial}"
        serial += 1
        deadline = time.monotonic() + 6
        while True:
            if time.monotonic() >= deadline:
                raise AssertionError(f"no result for {keys!r}, TUI tail {output[-350:]!r}")
            if select.select([fd], [], [], 0.1)[0]:
                output.extend(os.read(fd, 65536))
                assert all(data != b"?" for _, data in OSC52.findall(output)), f"clipboard query at {keys!r}"
            elif report.exists():
                break
        state = json.loads(report.read_text())
        assert state["provisioned"] and not state["errors"], state
        assert state["tmux"] == tmux, state
        assert state["term"] == ("tmux-256color" if tmux else "xterm-256color"), state
        assert state["mouse"] == state["clipboard"] == "", state
        actual = [base64.b64decode(data, validate=True) for _, data in OSC52.findall(output)]
        assert actual == copies, (keys, actual, copies)
        return state

    initial = step(b"")
    assert_welcome_size(initial, 32, 120, "large")
    assert b"Azalea.nvim" in output and b"Find files" in output, output[-500:]

    # Observe resize and first input without issuing a command that dismisses the welcome screen.
    assert_welcome_size(step((16, 40)), 16, 40, "compact")
    assert_welcome_size(step((10, 30)), 10, 30, "hidden")
    redraw_start = len(output)
    assert_welcome_size(step((24, 80)), 24, 80, "standard")
    restored = output[redraw_start:]
    assert b"Azalea.nvim" in restored and b"Find files" in restored, restored[-500:]

    inserted = ["abcdef", "xyz123", "END"]
    state = step(b"iabcdef\rxyz123\rEND\x1b")
    assert_welcome(state, "hidden", lines=inserted, modified=True)
    state = step((32, 120))
    assert state["ui"] == {"rows": 32, "columns": 120}, state
    assert_welcome(state, "hidden", lines=inserted, modified=True)

    for keys, lines, payload in cases:
        if payload is not None:
            copies.append(payload)
        state = step(keys + b":lua az_report()\r")
        assert not state["welcome"]
        if lines is not None:
            assert state["lines"] == lines, (keys, state)

    # Exercise the same fixture while a detail widget and then an embedded
    # filter own the active pane. Synchronize on Devon events, never sleeps.
    previous_tree = None
    narrow = False
    for action, event, hidden_count, text in [
        (b":lua az_layout()\r", "layout", 0, None),
        ((12, 40), "resize", 1, None),
        ((32, 120), "resize", 1, None),
        (b":lua az_filter()\r", "filter", 1, ""),
        (b"az", "typed", 1, "az"),
        ((12, 40), "resize", 2, "az"),
        (b"al", "typed", 2, "azal"),
        ((32, 120), "resize", 2, "azal"),
        (b"ea\r", "submitted:azalea", 2, None),
    ]:
        state = step(action)
        ui = state["ui"]
        if isinstance(action, tuple):
            narrow = action == (12, 40)
        assert ui["event"] == event and ui["hidden"] == hidden_count, ui
        assert ui["focused"] and ui["rebound"], ui
        assert ui["columns"] == (40 if narrow else 120), ui
        assert ui["orientation"] == ("single" if narrow else "horizontal"), ui
        assert ui["count"] == (2 if narrow else 3), ui
        if narrow:
            assert not ui["tree"], ui
        else:
            assert ui["tree"] and (event != "resize" or ui["tree"] != previous_tree), ui
            previous_tree = ui["tree"]
        if text is None:
            assert ui["detail"] and not ui["prompt"], ui
        else:
            assert ui["prompt"] and ui["mode"] == "i" and state["lines"] == [text], state
    final = step(b":lua az_close()\r")["ui"]
    assert final["event"] == "destroyed" and final["original"] and not final["stray"], final
    assert not re.search(r"\bE\d+:", final["messages"]), final

    # The trigger, remaining text and Enter must survive a single PTY write.
    # Re-enter the same job for Escape and check both callbacks again after idle.
    for action, event, mode, results in [
        (b":lua az_terminal()\r tt", "terminal", "t", []),
        (b"\x07alea\r", "closed", "nt", ["azalea"]),
        (b"i", "terminal", "t", ["azalea"]),
        (b"\x07draft", "typing", "i", ["azalea"]),
        (b"\x1b", "closed", "nt", ["azalea", None]),
        (b":lua az_settled()\r", "settled", "nt", ["azalea", None]),
    ]:
        state = step(action)
        ui = state["ui"]
        assert ui["event"] == event and ui["mode"] == mode and ui["alive"], ui
        assert ui["results"] == results, ui
        if event == "terminal":
            assert "Ctrl-\\ Ctrl-N" in ui["status"], ui
        if event == "settled":
            assert "Space tt" in ui["status"], ui
        if event == "typing":
            assert ui["prompt"] and not ui["origin"] and state["lines"] == ["azdraft"], state
        else:
            assert ui["origin"] and not any(state["lines"]), state


def statusline_cells(output, rows, columns, target_row):
    """Track cursor and SGR state for the controlled, ASCII-only redraw."""
    row = col = 1
    reverse = False
    background = None
    cells = [None] * columns
    reversed_writes = 0

    def erase(start, end):
        cells[start - 1:end] = [(" ", background)] * (end - start + 1)

    for match in ANSI_TOKEN.finditer(output.decode("utf-8")):
        token = match.group()
        if token.startswith("\x1b["):
            parameters, command = token[2:-1], token[-1]
            if not re.fullmatch(r"[0-9;:]*", parameters):
                continue  # Private and intermediate CSI sequences do not paint cells.
            fields = parameters.split(";")
            if command == "m":
                remaining = iter(fields)
                for field in remaining:
                    code, *subparams = field.split(":")
                    code = int(code or 0)
                    if code == 0:
                        reverse = False
                        background = None
                    elif code == 7:
                        reverse = True
                    elif code == 27:
                        reverse = False
                    elif code in (38, 48, 58):
                        # Consume the operands, which can themselves contain 0, 7 or 27.
                        kind = int(subparams[0] if subparams else next(remaining))
                        assert kind in (2, 5), token
                        size = 1 if kind == 5 else 3
                        values = subparams[-size:] if subparams else [next(remaining) for _ in range(size)]
                        color = int(values[0]) if kind == 5 else tuple(map(int, values))
                        if code == 48:
                            background = color
                    elif 40 <= code <= 47:
                        background = code - 40
                    elif 100 <= code <= 107:
                        background = code - 92
                    elif code == 49:
                        background = None
                continue

            arg = int(fields[0] or 0)
            count = arg or 1
            if command in ("H", "f"):
                row, col = count, int(fields[1] or 1) if len(fields) > 1 else 1
            elif command == "d":
                row = count
            elif command == "G":
                col = count
            elif command in ("A", "F"):
                row = max(1, row - count)
                if command == "F":
                    col = 1
            elif command in ("B", "E"):
                row = min(rows, row + count)
                if command == "E":
                    col = 1
            elif command == "C":
                col = min(columns, col + count)
            elif command == "D":
                col = max(1, col - count)
            elif command == "X" and row == target_row:
                cursor = min(col, columns)
                erase(cursor, min(columns, cursor + count - 1))
            elif command in ("J", "K") and arg in (0, 1, 2):
                # CSI 3 J only clears scrollback.
                if row == target_row:
                    cursor = min(col, columns)
                    erase(cursor if arg == 0 else 1, cursor if arg == 1 else columns)
                elif command == "J" and (
                    arg == 2 or (arg == 0 and row < target_row) or (arg == 1 and row > target_row)
                ):
                    erase(1, columns)
        elif token == "\r":
            col = 1
        elif token == "\n":
            row = min(rows, row + 1)
        elif token == "\b":
            col = max(1, col - 1)
        elif token == "\t":
            col = min(columns, ((col - 1) // 8 + 1) * 8 + 1)
        elif token[0] >= " " and token[0] != "\x7f":
            for char in token:
                if col > columns:
                    row, col = min(rows, row + 1), 1
                if row == target_row:
                    cells[col - 1] = (char, background)
                    if reverse:
                        reversed_writes += 1
                col += 1
    return cells, reversed_writes


def check_statusline_cells():
    cells, reversals = statusline_cells(b"\x1b[31;1H\x1b[7m\x1b[3J\x1b[27mOK", 32, 120, 31)
    assert reversals == 0 and cells == [("O", None), ("K", None)] + [None] * 118

    cells, reversals = statusline_cells(
        b"\x1b[30;1H\x1b[7mOther row\x1b[27m\x1b[31;1H"
        b"\x1b[38;5;7m\x1b[48;5;27m\x1b[38;2;7;0;27mOK",
        32, 120, 31,
    )
    assert reversals == 0 and cells[:2] == [("O", 27), ("K", 27)]

    for erase in (b"\x1b[2K", b"\x1b[0K", b"\x1b[2J"):
        cells, reversals = statusline_cells(b"\x1b[31;1H\x1b[7m" + erase + b"\x1b[27mOK", 32, 120, 31)
        assert reversals == 0 and cells == [("O", None), ("K", None)] + [(" ", None)] * 118, erase

    _, reversals = statusline_cells(b"\x1b[31;1H\x1b[7m Normal ", 32, 120, 31)
    assert reversals == len(" Normal ")


def exercise_statusline(home, env):
    fixture = home / "statusline.txt"
    fixture.write_text("Statusline fixture\n")
    env = env.copy()
    env.pop("COLORTERM", None)
    report = home / "report0"
    for background in ("dark", "light"):
        report.unlink(missing_ok=True)
        command = [env.get("NVIM_BIN", "nvim"), "-i", "NONE", fixture.name, "-c",
                   f"set laststatus=2 cmdheight=1 notermguicolors background={background}"
                   " | colorscheme default | let g:azalea_pty_statusline = 1"]
        with terminal(home, command, env, False) as fd:
            output = bytearray()
            deadline = time.monotonic() + 6
            while True:
                assert time.monotonic() < deadline, (background, output[-500:])
                if select.select([fd], [], [], 0.1)[0]:
                    output.extend(os.read(fd, 65536))
                elif report.exists():
                    break

        state = json.loads(report.read_text())
        assert state["provisioned"] and not state["errors"] and state["term"] == "xterm-256color", state
        ui = state["ui"]
        assert ui["scheme"] == "default" and ui["rgb"] is False and ui["background"] == background, ui
        cells, reversals = statusline_cells(output, ui["rows"], ui["columns"], ui["row"])
        assert reversals == 0, (background, f"{reversals} reverse-video writes to statusline cells")
        assert all(cell is not None for cell in cells), (background, cells)
        text = "".join(char for char, _ in cells)
        assert text == ui["text"] and text.startswith(" Normal ") and fixture.name in text, (ui, text)
        panel, alt, mode = (ui["colors"][key] for key in ("panel", "alternate", "mode"))
        assert all(isinstance(index, int) and 16 <= index <= 255 for index in (panel, alt, mode)), ui
        assert len({panel, alt, mode}) == 3, ui
        colors = [index for _, index in cells]
        assert set(colors) == {panel, alt, mode}, (ui, colors)
        assert colors[:len(" Normal ")] == [mode] * len(" Normal "), (ui, colors)
        start = text.index(fixture.name)
        assert colors[start:start + len(fixture.name)] == [panel] * len(fixture.name), (ui, colors)
        print(f"PASS direct PTY default {background} 256-color statusline, zero reverse-video cells "
              f"(panel {panel}, alternate {alt}, mode {mode})", flush=True)
    report.unlink()


def exercise_sessions(home, env):
    config = home / "config" / env["NVIM_APPNAME"] / "lua/azalea/local.lua"
    config.write_text("return { sessions = { auto_save = true, auto_restore = true } }\n")
    (home / ".git").mkdir()
    (home / "manual.txt").write_text("manual\n")
    (home / "auto.txt").write_text("auto\n")
    initial = home / "report0"

    def start(args, expected, keys=b""):
        initial.unlink(missing_ok=True)
        with terminal(home, [env.get("NVIM_BIN", "nvim"), *args], env, False) as fd:
            deadline = time.monotonic() + 6
            output = bytearray()
            while not initial.exists():
                assert time.monotonic() < deadline, output[-500:]
                if select.select([fd], [], [], 0.1)[0]:
                    output.extend(os.read(fd, 65536))
            state = json.loads(initial.read_text())
            assert not state["errors"] and (expected is None or state["lines"] == [expected]), state
            if keys:
                os.write(fd, keys)

    # A bare launch uses the most recent session. Explicit arguments win.
    start([], "", b":edit manual.txt\r ss:edit auto.txt\r")
    folder = home / "state" / env["NVIM_APPNAME"] / "azalea/sessions"
    snapshots = list(folder.glob("*.vim"))
    assert len(snapshots) == 2, snapshots
    manual = next(path for path in snapshots if not path.name.endswith(".auto.vim"))
    auto = next(path for path in snapshots if path.name.endswith(".auto.vim"))
    saved = manual.read_bytes()
    assert b"manual.txt" in saved and b"auto.txt" not in saved
    os.utime(manual, (1000, 1000))
    start([], "auto")
    start(["-c", "let g:session_test = 1"], "")
    checkpoint = (auto.stat().st_mtime_ns, auto.read_bytes())
    start(["manual.txt"], "manual")
    start(["manual.txt", "auto.txt"], "manual")
    start(["manual.txt"], "manual", b"ilocal draft\x1b sl")
    other = home / "extra project"
    (other / ".git").mkdir(parents=True)
    (other / "temp.txt").write_text("temp\n")
    start([str(other / "temp.txt")], "temp")
    roots = json.loads((folder.parent / "recent.json").read_text())
    assert roots[:2] == [str(other), str(home)], roots
    assert len(list(folder.glob("*.vim"))) == 2
    assert (auto.stat().st_mtime_ns, auto.read_bytes()) == checkpoint
    assert manual.read_bytes() == saved
    # A successful manual restore opts a quick visit into session tracking.
    os.utime(auto, (2000, 2000))
    start(["auto.txt"], "auto", b" sl")
    assert auto.stat().st_mtime > 2000 and b"edit manual.txt" in auto.read_bytes()
    # A newer manual checkpoint wins over an older exit snapshot.
    start([], "manual", b":edit auto.txt\r")
    assert b"edit auto.txt" in auto.read_bytes()
    os.utime(auto, (2000, 2000))
    os.utime(manual, (2000, 2000))
    start([], "manual", b":edit auto.txt\r")
    assert b"edit auto.txt" in auto.read_bytes()
    os.utime(auto, (2000, 2000))
    os.utime(manual, (3000, 3000))
    start([], "manual")
    start(["."], None, b"q:edit auto.txt\r")
    assert b"edit auto.txt" in auto.read_bytes() and manual.read_bytes() == saved
    assert b"$argadd ." not in auto.read_bytes(), "project-tree launch left a directory argument in the session"
    print("PASS PTY newest session, project launch, temporary visits and explicit restore", flush=True)


def exercise_largefile(home, env):
    nvim = env.get("NVIM_BIN", "nvim")
    subprocess.run([nvim, "--headless", "-u", "NONE", "-i", "NONE", "--noplugin", "-l", "scripts/parsers.lua"],
                   cwd=ROOT, env=env, check=True, timeout=180)
    fixture = home / "generated.c"
    fixture.write_text("static const int az_first_row[] = {\n" + "        1,\n" * 99998 + "}; /* az_final_row */\n")

    def wait_for(fd, marker):
        output = bytearray()
        deadline = time.monotonic() + 10
        while marker not in output:
            assert time.monotonic() < deadline, (marker, output[-500:])
            if select.select([fd], [], [], 0.1)[0]:
                output.extend(os.read(fd, 65536))

    # Send the first key on actual screen output, before waiting for any
    # scheduled VimEnter work. Use the same staged parsers for both runs.
    for tmux in (False, True):
        report = home / "jump.json"
        report.unlink(missing_ok=True)
        with terminal(home, [nvim, "-i", "NONE", fixture.name], env, tmux) as fd:
            wait_for(fd, b"az_first_row")
            start = time.monotonic()
            os.write(fd, b"G")
            wait_for(fd, b"az_final_row")
            elapsed = (time.monotonic() - start) * 1000
            os.write(fd, b":lua vim.fn.writefile({vim.json.encode({line=vim.fn.line('.'), "
                         b"deferred=vim.b.azalea_defer_treesitter})}, 'jump.json')\r")
        state = json.loads(report.read_text())
        assert state == {"line": 100000, "deferred": True}, state
        mode = "tmux" if tmux else "direct"
        print(f"PASS {mode} PTY C first key G to line 100000 in {elapsed:.1f} ms", flush=True)


def run(tmux):
    with tempfile.TemporaryDirectory(prefix="azpty-") as directory:
        home = Path(directory)
        env = os.environ.copy()
        for key in ("TMUX", "TMUX_PANE", "NVIM", "VIM", "VIMRUNTIME", "EXINIT", "VIMINIT", "NVIM_LOG_FILE",
                    "AZALEA_BACKUP_ROOT", "DISPLAY", "WAYLAND_DISPLAY", "LUA_INIT", "LUA_PATH", "LUA_CPATH"):
            env.pop(key, None)
        # A bare PTY has no terminal emulator to answer startup colour queries.
        env.update(NVIM_NOTTYFAST="1", AZALEA_ROOT=str(ROOT), HOME=directory, XDG_RUNTIME_DIR=directory, NVIM_APPNAME="azalea-pty",
                   TERM="xterm-256color", SHELL="/bin/sh")
        for kind in ("CONFIG", "DATA", "STATE", "CACHE"):
            env[f"XDG_{kind}_HOME"] = str(home / kind.lower())
        for kind in ("CONFIG", "DATA"):
            env[f"XDG_{kind}_DIRS"] = str(home / (kind.lower() + "-dirs"))
        subprocess.run([sys.executable, ROOT / "tests/mirrors.py"], env=env, check=True)
        subprocess.run(["sh", ROOT / "install.sh", "--install", "--plugin-cache", env["AZALEA_PLUGIN_CACHE"]],
                       env=env, check=True, timeout=180)
        # Run before the driver would serialize the entire buffer on VimEnter.
        if not tmux and env.get("AZALEA_PARSER_CACHE"):
            exercise_largefile(home, env)
        # Exercise a bare startup. Any -c command suppresses the welcome hints.
        with (home / "config" / env["NVIM_APPNAME"] / "init.lua").open("a") as init:
            init.write("\n" + DRIVER)
        command = [env.get("NVIM_BIN", "nvim"), "-i", "NONE"]
        with terminal(home, command, env, tmux) as fd:
            exercise(home, fd, tmux)
        mode = "tmux-256color set-clipboard=on xterm*:clipboard" if tmux else "direct"
        print(f"PASS PTY welcome lifecycle, OSC 52, Devon reflow and terminal prompt "
              f"NVIM_NOTTYFAST=1 TERM=xterm-256color {mode}", flush=True)
        if not tmux:
            exercise_statusline(home, env)
            exercise_sessions(home, env)


if __name__ == "__main__":
    if sys.argv[1:] != ["--isolated"]:
        os.execvp("unshare", ["unshare", "-rn", "--", sys.executable, __file__, "--isolated"])
    check_statusline_cells()
    run(False)
    run(True)
