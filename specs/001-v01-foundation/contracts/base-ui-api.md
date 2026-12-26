# Contract: Base UI Host Bridge and Devon Client API

**Feature**: [spec.md](../spec.md) | **Data Model**: [data-model.md](../data-model.md) | **Toolkit Design**: [UI_TOOLKIT_DESIGN.md](../../../docs/UI_TOOLKIT_DESIGN.md)

## 1. Module Surface (`require("azalea.ui")`)

Azalea's host bridge consists of `lua/azalea/ui/init.lua` and `lua/azalea/ui/theme.lua`. Test the bridge on Neovim `0.12.0`, `0.12.6` and `0.13.0` with `vim.o.mouse == ""`. [Devon `v0.2.1`](../research.md#d1-nine-locked-v01-foundation-revisions-lazy-lockjson) requires Neovim `>= 0.12.0` and has zero external runtime dependencies. It exposes API level 2 while Azalea uses its level 1 interfaces.

| Interface | Contract |
| --- | --- |
| `ui.REQUIRED_DEVON_API_LEVEL` / `ui.REQUIRED_DEVON_FEATURES` | Single canonical compatibility contract shared by `ui.setup()` and `:checkhealth azalea` check 7 (exposed starting in Slice 2 bootstrap `T016` so Phase 4 health and Phase 6 bridge share one source): minimum `api_level = 1` and required `devon.has(feature)` keys `{ "layout", "tree", "table", "log", "prompt", "confirm", "actions", "status", "buf" }`, plus a shared `ui.check_devon(devon?)` helper so host setup and health diagnostics never disagree on compatibility. [Toolkit capability table](../../../docs/UI_TOOLKIT_DESIGN.md#52-初始化主题令牌与能力协商) |
| `ui.setup(opts?)` | Idempotent host initialization with `{ register_ui_input?: boolean, register_ui_select?: boolean }`. Both flags default to `true`. Validate `devon.api_level` and every key in `ui.REQUIRED_DEVON_FEATURES` via `ui.check_devon(devon)` (`devon.has(feature)`), then configure Devon once. When enabled, install Core `mini.input` as global `vim.ui.input` and register Core `fzf-lua` for `vim.ui.select` with `{ no_hide = true }`. Selection calls back once with `(item, idx)`, and Escape calls back once with `(nil, nil)`. |
| `ui.theme` | The host theme module, `require("azalea.ui.theme")`, supplies `Devon*` semantic highlight links (`table<string, string \| table>`) aligned with `catppuccin-mocha` and a readable native `default` fallback, plus `icons = { preset = "ascii" }` by default or `{ preset = "nerd" }` for Azalea `icon_style = "glyph"`. Override only [Devon icon slots](https://github.com/poryatlas/devon.nvim/blob/4cf867648d1e94c5e165c9962f5eead3babe3e5f/doc/devon.txt) such as `collapsed`, `expanded`, `truncate`, `mark` and `loading`. Devon owns relinking after `ColorScheme`. |
| `ui.notify(text, level?, opts?)` | Pass through to `devon.notify(text, level, opts)`. Without `opts.key`, Devon delegates a one-shot message to its notification sink, resolving the current `vim.notify` when the host uses the default sink. Keyed calls update Devon's concurrent progress entries. |
| `ui.status(opts?)` | Pass `{ max_width?: integer, escape_statusline?: boolean }` through to `devon.status(opts)`. Devon sanitizes line breaks, truncates by display width, and returns `""` when idle. The `mini.statusline` segment calls `ui.status({ escape_statusline = true })` to escape literal `%` as `%%` exactly once. |
| Session teardown (`devon.close_all()`) | Before saving an explicit session in `lua/azalea/core/sessions.lua`, invoke `devon.close_all()` (when `package.loaded["devon"]` is loaded) to release Devon-owned scratch views. Abort the save on cleanup failure. Borrowed buffers remain with their owners. |

`devon.help.attach()` belongs to `actions` and `devon.yank()` to `buf`. Passing `"help"` or `"yank"` to `devon.has()` returns `false`. A client using `devon.popup()` or `devon.split()` directly also checks `win`. Missing Devon, an insufficient API level or a missing capability must produce an actionable diagnostic before setup.

The host makes one setup call per Neovim process. The first successful call fixes adapter flags for that process. An explicitly disabled adapter leaves the corresponding global callback untouched and receives `INFO` in health checks. The `on_status_change` callback redraws `mini.statusline` when Devon's shared progress slot changes.

```lua
require("devon").setup({
  border = "rounded",
  help_key = "g?",
  icons = host_icons,
  highlights = host_theme_links,
  on_status_change = redraw_statusline,
})
```

Leave global `vim.o.winborder` unset at `""`. The locked `folke/lazy.nvim` `v11.17.5` `lazy_backdrop` inherits the global option, and a non-empty border shrinks its frame. Optional Tier-3 `leetcode.nvim` uses `NuiLayout`. Devon supplies explicit borders for every float in Azalea, using `"rounded"` for visible floats and `"none"` for structural containers and tiny-screen fit fallback.

## 2. Devon Console Components

- **Windows and layout** use `devon.layout.new({ mode = "float", panes = panes, on_pane_rebind = callback })` with one or two panes. The fixture uses a tree and a detail pane with interchangeable table and log views. The callback receives `(name, winid)` where a hidden pane can have `winid == nil`. Use `layout:pane(name)` for mounting, including `devon.prompt({ pane = pane }, done)`. Reflow preserves the console and filter. Devon owns resize handlers and releases them on teardown. Destroy the layout when finished.
- **Keyboard help** uses `devon.help.attach(bufnr, specs, opts)` and a shared action table for mappings, footer or `winbar`, and the default `g?` reference in console buffers. `?` remains native reverse search. Borrowed editable code buffers keep their existing help mappings unless explicitly opted in.
- **Trees and tables** use `devon.tree.new(opts)` and `devon.table.new({ columns = columns })` with stable IDs so expansion, selection, and row actions resolve correctly after refresh or reorder. Tables use `strdisplaywidth()` for layout and UTF-8 byte ranges from the rendered line for extmarks and cell updates. Devon deletes owned scratch buffers on `:destroy()` and preserves caller-owned buffers, clearing only its own decorations, mappings, and autocmds. Native text supports `/` search, `yy`, and explicit `"+y`. `devon.yank` copies raw values on explicit request.
- **Streaming logs** use `devon.log.new(opts)` in a native searchable buffer. Bounded batched appends and top trimming preserve the viewport of readers away from the tail. Auto-follow applies when enabled and the window is already at the tail.
- **Live filters** use `handle = devon.prompt(opts, done)` with `filetype = "devon_prompt"`. The handle supports `handle:cancel()` immediately. Devon schedules coalesced `on_change` callbacks outside textlock to avoid `E565`, and suppresses pending changes after completion. On submit, read the current buffer text to preserve rapid typing and normalize multi-line paste. Stop insert mode, close the floating prompt or restore the embedded pane, restore valid focus, and call `done(text)` exactly once. Escape, Ctrl-C, owner close, and programmatic cancellation follow the same completion order with `done(nil)`.
- **Terminal input** starts in a live `:terminal` window in Terminal mode (`t`). The prompt must enter Insert mode (`i`) and accept consecutive keystrokes without an extra mode switch. Both submit and cancel return focus to the original terminal window and buffer in Terminal-Normal mode (`nt`).
- **Confirmation** uses `handle = devon.confirm(opts, done)` with required `opts.title` and Cancel preselected. For a record-specific action set `opts.bind = { widget = widget, id = id }`. Explicit confirmation calls `done(true)` once. Cancel, Escape, `q`, external close, `handle:cancel()`, or disappearance of a bound record call `done(false)` once.
- **Concurrent progress** uses `devon.notify` and `devon.status`. The single-line slot shows the latest message with `(+N)` when other entries are active and space permits. After a completed entry's `clear_after_ms` interval (default `3000` ms), the slot falls back to the next most recent entry. Completed warnings and errors also reach the one-shot notification sink.

## 3. Portable Standalone Client Contract (`clients/nvim/`)

- Declare `dependencies = { "poryatlas/devon.nvim" }` in the client plugin spec. At runtime, call `require("devon")` directly and check `devon.api_level` and `devon.has(...)` for the features used. If a capability is missing, surface actionable upgrade guidance and skip the unavailable action.
- Reserve `devon.setup()` for the host. Clients use the same Devon calls in either environment, with zero `azalea.*` imports or probes. Use `"<client>:<op>"` progress keys so concurrent clients share one progress slot with independent entries.
- Test the same fixture in a clean `-u NONE -i NONE --noplugin` process with empty `XDG_*` roots, Azalea absent from `runtimepath`, and only locked `devon.nvim` and the fixture loaded. It opens, renders readable content using Devon's lazy defaults, reflows, and closes cleanly. In an Azalea session the fixture automatically inherits host styling and reports progress to the host statusline.
