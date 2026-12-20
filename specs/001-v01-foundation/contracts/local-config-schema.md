# Contract: Local Configuration Schema (`lua/azalea/local.lua` & `lua/azalea/config.lua`)

**Feature**: [spec.md](../spec.md) | **Data Model**: [data-model.md](../data-model.md)

## 1. Loading & Validation Semantics (`require("azalea.config")`)

- `config.load(opts?)` checks strictly whether `lua/azalea/local.lua` exists inside the selected configuration root `(opts and opts.config_root or vim.fn.stdpath("config")) .. "/lua/azalea/local.lua"` via `vim.uv.fs_stat()` before loading it via `loadfile()` — NEVER scanning unrelated `&runtimepath` entries via `nvim_get_runtime_file`, and never creating or committing the file.
- **Trust boundary**: `local.lua` is trusted user Lua code; Azalea's read-only probes guarantee zero writes by Azalea itself (`NVIM_LOG_FILE=/dev/null` and disjoint disposable `XDG_*`), while user Lua inside `local.lua` runs with normal user privileges.
- **Absent file**: Returns built-in defaults with **zero** diagnostics.
- **Existing file with load/syntax/runtime error or non-table return**: Distinct from absence! Any syntax error, runtime exception (including a failing nested `require(...)` inside `local.lua`), or non-table return discards the file completely, loads built-in defaults for all fields, appends a structured `error` entry to `config.diagnostics` (including the exact error text), schedules one non-blocking startup warning, and flags `:checkhealth azalea` as `ERROR`.
- **Valid table with mixed valid/invalid fields (defined validation units)**:
  - **Top-level scalars** (`colorscheme`, `icon_style`, `autoformat`): validated individually; invalid scalar keeps its default + records a `warn` diagnostic.
  - **Typed containers** (`largefile`, `features`, `tools`, `toolchains`, `projects`): validate `type(container) == "table"` BEFORE traversing! If a container has the wrong type (e.g., `features = "all"` or `largefile = 42`), discard THAT container as a unit (retaining its defaults and recording one container-level `warn`) while applying all valid sibling top-level fields and containers.
  - **Container fields**:
    - `largefile`: `max_bytes` and `max_lines` validated independently as positive integers (`> 0` and integral).
    - `features` (17 exact PRD keys) & `tools` (3 exact PRD keys): known keys validated as booleans; unknown keys or non-boolean values warn and fall back per key.
    - `toolchains`: each tool key and path value validated as non-empty strings (executability checked at resolution/health time per Section 4).
    - `projects`: keyed by non-empty project root string mapping to a table. On load, every project root key is expanded via `vim.fn.expand(key)` and canonicalized via `vim.uv.fs_realpath(expanded)` (falling back to `vim.fs.normalize(expanded)` when the path does not exist on this host) so `["~/src/example-cpp"]` matches `root.resolve()`. Inside each project table:
      - Plain CLI tool overrides (such as `fzf`, `rg`, `fd`, `git`, `clang_format`) live under **`projects[root].toolchains`** (`table<string, string>`, validated per entry identically to top-level `toolchains`).
      - Structured language-server bindings such as `cpp_lsp = { server, cmd, args? }` are validated **atomically as a unit** (required `server` string, required `cmd` string, optional `args` list of strings) so a partially valid record is discarded whole with a diagnostic rather than pairing one server with another command, while valid sibling project records/bindings remain applied.

## 2. Canonical Schema & Defaults

```lua
return {
  colorscheme = nil,            -- nil -> "catppuccin-mocha" on confirmed RGB, native "default" otherwise
  icon_style = "ascii",         -- "ascii" | "glyph"
  autoformat = false,           -- stored boolean in v0.1, formatting and <leader>cf arrive in v0.2
  largefile = {
    max_bytes = 1048576,        -- 1 MiB (checked on BufReadPre, inclusive >=)
    max_lines = 25000,          -- 25,000 lines (checked on BufReadPost, inclusive >=)
  },
  features = {
    mini_ai = false,
    mini_pairs = false,
    mini_tabline = false,
    mini_notify = false,
    ts_comments = false,
    quicker = false,
    treesitter_context = false,
    render_markdown = false,
    aerial = false,
    fidget = false,
    lazydev = false,
    clangd_extensions = false,
    friendly_snippets = false,
    nvim_lint = false,
    codediff = false,
    mason = false,
    osc52_bidirectional = false, -- active in v0.1; remaining feature switches wired in v0.2
  },
  tools = {
    octo = false,
    leetcode = false,
    lazygit = false,
  },
  toolchains = {
    -- Explicit host executable paths (e.g., fzf = "/usr/bin/fzf", rg = "/usr/bin/rg", fd = "/usr/bin/fd")
  },
  projects = {
    -- Keyed by trusted project root path (expanded and canonicalized on load):
    -- ["~/src/example-cpp"] = {
    --   toolchains = { rg = "/usr/bin/rg" },
    --   cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } },
    -- },
  },
}
```

## 3. Colorscheme Provider Gating Rule

| `colorscheme` value | `catppuccin/nvim` spec enabled? | Applied scheme on confirmed truecolor | Applied scheme on low-color terminal |
| --- | --- | --- | --- |
| `nil` | `true` (`lazy = true`) | `catppuccin-mocha` (spec explicitly loaded before `:colorscheme`) | `default` (spec stays unloaded) |
| `^catppuccin` (e.g. `catppuccin-latte`) | `true` (`lazy = true`) | Requested `catppuccin*` flavor (spec explicitly loaded first) | `default` (spec stays unloaded) |
| Any other string (e.g. `"habamax"`) | `false` | Requested scheme | Requested scheme (or `default` fallback on error) |

Disabling the Catppuccin spec only changes runtime activation. Its pinned checkout remains mandatory in all profiles. In v0.1, `autoformat` is validated and stored only. Even an explicit `true` registers no save hook or formatting mapping.

## 4. Executable Resolution Precedence (`lua/azalea/core/toolchains.lua`)

The resolver follows the [Constitution](../../../.specify/memory/constitution.md) and [PRD REQ-TOOL-01](../../../docs/PRD.md#req-tool-01).

### Resolution context

`toolchains.resolve(name, opts?)` uses **host scope** when `opts` or `opts.root` is omitted or nil. Lua treats `{ root = nil }` and `{}` identically. The resolver never infers a project from the current buffer or cwd.

- In Neovim, capture the initiating buffer's canonical root once per operation, before opening a picker, replacement panel or diagnostic window. Pass `{ root = canonical_root }` explicitly to every resolution for that operation, including Git. Use the same root for the search cwd. See the [root and navigation rules](health-and-core.md#3-built-in-guards-root-session--terminal-luaazaleacore) and [health context](health-and-core.md#4-passive-health-diagnostics-luaazaleahealthlua-checkhealth-azalea).
- Installer Phase B validates host bindings for `fzf`, `rg` and `fd`. In copy mode, use the recognized installed Azalea copy's profile or defaults, excluding the source checkout's private profile. In symlink mode, use the source checkout's profile or defaults. During installation, use the snapshot acquired under destination locks. Read-only `--check [--symlink]` applies the same profile selection without locks and reports that project overrides apply only in matching editor contexts.
- `--git` and `GIT_BIN` select Git for installer operations only. Runtime and health resolve Git from the profile and initiating root. No consumer changes global `vim.env.PATH`.

### Resolution results

Follow the [ExecutableResolutionResult schema](../data-model.md#31-executableresolutionresult-luaazaleacoretoolchainslua). Every v0.1 result carries the requested `name` and `managed_tier = "not_provisioned_in_v0.1"`, including early returns. The resolver consumes the validated profile from Section 1.

1. For a supplied root, check `projects[canonical_root].toolchains[name]`. A structured language-server record such as `cpp_lsp` stays atomic and does not supply a plain CLI binding.
2. If no project binding applies, check `toolchains[name]`. For either explicit tier, a declared path must itself be executable. If missing or non-executable, return `broken` immediately with that source, path and actionable error. Never substitute a lower tier or retry a different binary.
3. Check the managed artifact slot. Only verified platform, ABI and digest matches may supply a managed executable. The slot is unprovisioned in v0.1.
4. Only after the preceding tiers are absent or unprovisioned, use read-only `vim.fn.exepath(name)` discovery. Return `missing` with `source = "none"` if discovery fails.

Representative complete results (nil denotes an absent optional field in Lua):

```lua
local examples = {
  { name = "rg", status = "ok", source = "project", path = "/opt/tools/rg",
    managed_tier = "not_provisioned_in_v0.1", error = nil },
  { name = "git", status = "broken", source = "toolchains", path = "/opt/tools/git",
    managed_tier = "not_provisioned_in_v0.1", error = "Fix the non-executable toolchains.git path" },
  { name = "fzf", status = "ok", source = "host_path", path = "/usr/bin/fzf",
    managed_tier = "not_provisioned_in_v0.1", error = nil },
  { name = "fd", status = "missing", source = "none", path = nil,
    managed_tier = "not_provisioned_in_v0.1", error = "Install fd or set toolchains.fd" },
}
```

Installer Phase B (including `--check`) and `:checkhealth azalea` additionally verify that the selected `fzf` reports version `>= 0.36.0`. An older version fails installer readiness with exit `2` and health with `ERROR`. Version checks cannot trigger fallback. Consumers use the exact resolved paths for the same root and profile, and report resolution failures before invoking a plugin that might otherwise search `PATH` itself.
