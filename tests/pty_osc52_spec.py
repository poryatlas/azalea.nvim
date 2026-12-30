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
DRIVER = r"""
local serial = 0
function az_report(ui)
  local report = { ui = ui, mouse = vim.o.mouse, clipboard = vim.o.clipboard, errors = vim.v.errmsg,
    lines = vim.api.nvim_buf_get_lines(0, 0, -1, false), provisioned = vim.g.azalea_provisioned,
    term = vim.env.TERM, tmux = vim.env.TMUX ~= nil,
    welcome = vim.b.azalea_welcome == true, modified = vim.bo.modified }
  local file = vim.env.HOME .. "/report" .. serial
  vim.fn.writefile({vim.json.encode(report)}, file .. ".tmp")
  assert(vim.uv.fs_rename(file .. ".tmp", file))
  serial = serial + 1
end
vim.api.nvim_create_autocmd("VimEnter", {once = true, callback = vim.schedule_wrap(function()
  assert(vim.v.vim_did_enter == 1)
  az_report()
end)})

local api = vim.api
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


def exercise(home, fd, tmux):
    output = bytearray()
    cases = [
        (b"iabcdef\rxyz123\rEND\x1b", ["abcdef", "xyz123", "END"], None),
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
    assert initial["welcome"] and not initial["modified"] and initial["lines"] == [""], initial
    assert b"Azalea.nvim" in output and b"Find files" in output, output[-500:]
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


def run(tmux):
    with tempfile.TemporaryDirectory(prefix="azpty-", dir="/tmp") as directory:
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
        # Exercise a bare startup. Any -c command suppresses the welcome hints.
        with (home / "config" / env["NVIM_APPNAME"] / "init.lua").open("a") as init:
            init.write("\n" + DRIVER)
        command = [env.get("NVIM_BIN", "nvim"), "-i", "NONE"]
        with terminal(home, command, env, tmux) as fd:
            exercise(home, fd, tmux)
        if not tmux:
            exercise_sessions(home, env)
        mode = "tmux-256color set-clipboard=on xterm*:clipboard" if tmux else "direct"
        print(f"PASS PTY OSC 52, Devon reflow and terminal prompt NVIM_NOTTYFAST=1 TERM=xterm-256color {mode}", flush=True)


if __name__ == "__main__":
    if sys.argv[1:] != ["--isolated"]:
        os.execvp("unshare", ["unshare", "-rn", "--", sys.executable, __file__, "--isolated"])
    run(False)
    run(True)
