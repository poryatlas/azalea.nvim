# Contract: Base UI Host Bridge and Devon Client API

**Feature**: [spec.md](../spec.md) | **Data Model**: [data-model.md](../data-model.md) | **Toolkit Design**: [UI_TOOLKIT_DESIGN.md](../../../docs/UI_TOOLKIT_DESIGN.md)

## 1. Module Surface (`require("azalea.ui")`)

Azalea's host bridge consists of `lua/azalea/ui/init.lua` and `lua/azalea/ui/theme.lua`. The bridge supports Neovim `0.12.0` and `0.12.6` with `vim.o.mouse == ""`. The standalone toolkit `poryatlas/devon.nvim` requires Neovim `>= 0.11.0` and has zero external runtime dependencies.

| Interface | Contract |
| --- | --- |
| `ui.REQUIRED_DEVON_API_LEVEL` / `ui.REQUIRED_DEVON_FEATURES` | Single canonical compatibility contract shared by `ui.setup()` and `:checkhealth azalea` check 7: minimum `api_level = 1` and required `devon.has(feature)` keys `{ "layout", "tree", "table", "log", "prompt", "confirm", "help", "status", "yank" }`, plus a shared `ui.check_devon(devon?)` helper so host setup and health diagnostics never disagree on compatibility. |
| `ui.setup(opts?)` | Idempotent host initialization with `{ register_ui_input?: boolean, register_ui_select?: boolean }`. Both flags default to `true`. Validate `devon.api_level` and every key in `ui.REQUIRED_DEVON_FEATURES` via `ui.check_devon(devon)` (`devon.has(feature)`), then configure Devon once. When enabled, install Core `mini.input` as global `vim.ui.input` and register Core `fzf-lua` for `vim.ui.select` with `{ no_hide = true }`. Selection calls back once with `(item, idx)`, and Escape calls back once with `(nil, nil)`. |
| `ui.theme` | The host theme module, `require("azalea.ui.theme")`, supplies `Devon*` semantic highlight links aligned with `catppuccin-mocha` and a readable native `default` fallback. Use ASCII icons by default and glyphs when the user opts in. Devon owns relinking after `ColorScheme`. |
| `ui.notify(text, level?, opts?)` | Pass through to `devon.notify(text, level, opts)`. Without `opts.key`, Devon delegates a one-shot message to its notification sink, resolving the current `vim.notify` when the host uses the default sink. Keyed calls update Devon's concurrent progress entries. |
| `ui.status(opts?)` | Pass `{ max_width?: integer, escape_statusline?: boolean }` through to `devon.status(opts)`. Devon sanitizes line breaks, truncates by display width, and returns `""` when idle. The `mini.statusline` segment calls `ui.status({ escape_statusline = true })` to escape literal `%` as `%%` exactly once. |

The host makes one setup call per Neovim process. The `on_status_change` callback redraws `mini.statusline` when Devon's shared progress slot changes.

```lua
require("devon").setup({
  border = "rounded",
  help_key = "g?",
  icons = host_icons,
  highlights = host_theme_links,
  on_status_change = redraw_statusline,
})
```

Leave global `vim.o.winborder` unset at `""`. The locked `folke/lazy.nvim` `v11.17.5` `lazy_backdrop` inherits the global option, and a non-empty border shrinks its frame. Optional Tier-3 `leetcode.nvim` uses `NuiLayout`. Devon supplies explicit borders for every float in Azalea, using `"rounded"` for visible floats and `"none"` for structural containers.

## 2. Devon Console Components

- **Windows and layout** use `devon.popup`, `devon.split`, and `devon.layout`. Each mounted layout owns one disposable global `VimResized` augroup. When a pane window is rebuilt on resize, the layout dispatches `pane_rebind(pane_name, new_winid)` so attached controls and layout-owned prompts follow the pane. Internal reflow preserves the console and open filter. External close tears down sibling panes and releases owned event handlers. Buffer-local autocmds use `buffer` alone for buffer scoping on both Azalea endpoints.
- **Keyboard help** uses `devon.help` and a shared action table for mappings, footer or `winbar`, and the default `g?` reference in console buffers. `?` remains native reverse search. Borrowed editable code buffers keep their existing help mappings unless explicitly opted in.
- **Trees and tables** use `devon.tree` and `devon.table` with stable IDs so expansion, selection, and row actions resolve correctly after refresh or reorder. Tables use `strdisplaywidth()` for layout and UTF-8 byte ranges from the rendered line for extmarks and cell updates. Devon deletes owned scratch buffers on `:destroy()` and preserves caller-owned buffers, clearing only its own decorations, mappings, and autocmds. Native text supports `/` search, `yy`, and explicit `"+y`. `devon.yank` copies raw values on explicit request.
- **Streaming logs** use `devon.log` in a native searchable buffer. Bounded batched appends and top trimming preserve the viewport of readers away from the tail. Auto-follow applies when enabled and the window is already at the tail.
- **Live filters** use `devon.prompt(opts, done) -> cancel` with `filetype = "devon_prompt"`. Return `cancel()` immediately, schedule coalesced `on_change` callbacks outside textlock to avoid `E565`, and suppress pending changes after completion. On submit, read the current buffer text to preserve rapid typing and normalize multi-line paste. Stop insert mode, close the window, restore valid focus, and call `done(text)` exactly once. Escape, Ctrl-C, owner close, and programmatic cancellation follow the same completion order with `done(nil)`.
- **Confirmation** uses `devon.confirm(opts, done)` with Cancel preselected. Explicit confirmation calls `done(true)` once. Cancel, Escape, `q`, external close, programmatic cancellation, or disappearance of a bound record call `done(false)` once.
- **Concurrent progress** uses `devon.notify` and `devon.status`. The single-line slot shows the most recently updated key with `(+N)` when other entries are active. After a completed entry's `clear_after_ms` interval (default `3000` ms), the slot falls back to the next most recent entry. Completed warnings and errors also reach the one-shot notification sink.

## 3. Portable Standalone Client Contract (`clients/nvim/`)

- Declare `dependencies = { "poryatlas/devon.nvim" }` in the client plugin spec. At runtime, call `require("devon")` directly and check `devon.api_level` and `devon.has(...)` for the features used. If a capability is missing, surface actionable upgrade guidance and skip the unavailable action.
- Reserve `devon.setup()` for the host. Clients use the same Devon calls in either environment, with zero `azalea.*` imports or probes. Use `"<client>:<op>"` progress keys so concurrent clients share one progress slot with independent entries.
- Test the same fixture in a clean `-u NONE -i NONE --noplugin` process with empty `XDG_*` roots, Azalea absent from `runtimepath`, and only locked `devon.nvim` and the fixture loaded. It opens, renders readable content using Devon's lazy defaults, reflows, and closes cleanly. In an Azalea session the fixture automatically inherits host styling and reports progress to the host statusline.
