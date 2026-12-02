# Contract: Local Configuration Schema (`lua/azalea/local.lua` & `lua/azalea/config.lua`)

**Feature**: [spec.md](../spec.md) | **Data Model**: [data-model.md](../data-model.md)

## 1. Loading & Validation Semantics (`require("azalea.config")`)

- `config.load()` first checks whether `lua/azalea/local.lua` exists on runtimepath (`vim.api.nvim_get_runtime_file("lua/azalea/local.lua", false)`) without ever creating it or committing it to Git.
- **Absent file**: Returns built-in defaults with **zero** diagnostics.
- **Existing file with load/syntax/runtime error or non-table return**: Distinct from absence! Any syntax error, runtime exception (including a failing nested `require(...)` inside `local.lua`), or non-table return discards the file completely, loads built-in defaults for all fields, appends a structured `error` entry to `config.diagnostics` (including the exact error text), schedules one non-blocking startup warning, and flags `:checkhealth azalea` as `ERROR`.
- **Valid table with mixed valid/invalid fields (defined validation units)**:
  - **Top-level scalars** (`colorscheme`, `icon_style`, `autoformat`): validated individually; invalid scalar keeps its default + records a `warn` diagnostic.
  - **Typed containers** (`largefile`, `features`, `tools`, `toolchains`, `projects`): validate `type(container) == "table"` BEFORE traversing! If a container has the wrong type (e.g., `features = "all"` or `largefile = 42`), discard THAT container as a unit (retaining its defaults and recording one container-level `warn`) while applying all valid sibling top-level fields and containers.
  - **Container fields**:
    - `largefile`: `max_bytes` and `max_lines` validated independently as positive integers (`> 0` and integral).
    - `features` (17 exact PRD keys) & `tools` (3 exact PRD keys): known keys validated as booleans; unknown keys or non-boolean values warn and fall back per key.
    - `toolchains`: each tool key and path value validated as non-empty strings (executability checked at resolution/health time per Section 4).
    - `projects`: keyed by non-empty canonical project root string mapping to a table; structured bindings such as `cpp_lsp = { server, cmd, args? }` are validated **atomically as a unit** (required `server` string, required `cmd` string, optional `args` list of strings) so a partially valid record is discarded whole with a diagnostic rather than pairing one server with another command, while valid sibling project records/bindings remain applied.

## 2. Canonical Schema & Defaults

```lua
return {
  colorscheme = nil,            -- nil -> "catppuccin-mocha" on confirmed RGB, native "default" otherwise
  icon_style = "ascii",         -- "ascii" | "glyph"
  autoformat = false,           -- boolean; explicit <leader>cf formatting by default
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
    -- Keyed by canonical trusted project root path:
    -- ["~/src/example-cpp"] = {
    --   cpp_lsp = { server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } },
    -- },
  },
}
```

## 3. Colorscheme Provider Gating Rule

| `colorscheme` value | `catppuccin/nvim` spec enabled? | Applied scheme on confirmed truecolor | Applied scheme on low-color terminal |
| --- | --- | --- | --- |
| `nil` | `true` | `catppuccin-mocha` (spec explicitly loaded before `:colorscheme`) | `default` |
| `^catppuccin` (e.g. `catppuccin-latte`) | `true` | Requested `catppuccin*` flavor (spec explicitly loaded first) | `default` |
| Any other string (e.g. `"habamax"`) | `false` | Requested scheme | Requested scheme (or `default` fallback on error) |

## 4. Executable Resolution Precedence (`lua/azalea/core/toolchains.lua`)

The resolver follows the [Constitution](../../../.specify/memory/constitution.md) and [PRD REQ-TOOL-01](../../../docs/PRD.md#req-tool-01).

1. **Trusted project override** (`projects[canonical_root]` binding for the tool/server):
   - If declared and executable (`vim.fn.executable(cmd) == 1`): return `{ status = "ok", source = "project", path = cmd }`.
   - If declared and missing or non-executable: **HALT** and return `{ status = "broken", source = "project", path = cmd, error = ... }`. Never silently fall through to a different binary.
2. **Declared host executable** (`toolchains[name]`):
   - If declared and executable: return `{ status = "ok", source = "toolchains", path = cmd }`.
   - If declared and missing or non-executable: **HALT** and return `{ status = "broken", source = "toolchains", path = cmd, error = ... }`. Never silently fall through.
3. **Verified managed artifact tier** (platform-, ABI-, and digest-verified managed artifact slot):
   - In **v0.1**, no managed tool artifacts are provisioned (managed tool provisioning arrives in v0.2). The resolver checks the managed-artifact hook, records `managed_tier = "not_provisioned_in_v0.1"`, and continues only when Tiers 1–2 did not declare a broken explicit binding.
4. **Read-only host `PATH` discovery** (baseline fallback when Tiers 1–3 are unset/unprovisioned):
   - Performs read-only `vim.fn.exepath(name)` lookup on unmodified host `PATH`, returning `{ status = "ok", source = "host_path", path = resolved, managed_tier = "not_provisioned_in_v0.1" }` or `{ status = "missing", source = "none", managed_tier = "not_provisioned_in_v0.1", error = ... }`.

**Shared-Result, Lock Timing & PATH Invariants**:
- During `install.sh --install` (copy mode), Phase B validates `toolchains.resolve()` AFTER acquiring destination locks against the locked snapshot of the existing recognized Azalea copy's installed `local.lua` (excluding `--source`, or defaults if absent); during `install.sh --install --symlink`, Phase B validates against `--source/lua/azalea/local.lua` (or defaults if absent). During read-only `install.sh --check [--symlink]`, Phase B applies the exact same mode-specific rule read-only (`--source/lua/azalea/local.lua` when `--symlink` is passed; existing recognized Azalea copy's installed `local.lua` or defaults otherwise).
- Installer Phase B checks, `:checkhealth azalea`, `fzf-lua` (`fzf`, `rg`, `fd`), and `grug-far.nvim` (`rg`) MUST consume the exact same `toolchains.resolve(name, opts)` contract so readiness, health, and runtime execution never disagree.
- `vim.env.PATH` MUST NEVER be modified by configuration loading, tool resolution, or plugin setup.
