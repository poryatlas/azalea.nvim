# Editor contracts

- Keep the [installer CLI](../../../docs/PRD.md#installer-contract) and [profile schema](../../../docs/PRD.md#local-configuration). Read the existing copy profile for upgrades and the checkout profile for symlinks. Unselected plugins may be absent. Never run plugin build hooks on startup.
- Prepare C and C++ syntax explicitly with `scripts/parsers.lua`. Verify ABI, highlight, fold and text-object queries. Preserve native Visual `an` and `in`.
- Default to clangd. Use trusted `projects[root].cpp_lsp` with `server`, `cmd` and optional `args` for a separate compilation database or ccls. Pass one resolved `clang_format` stdin and the real filename on `<leader>cf`. Save formatting defaults off.
- Expose hunk operations independently from Fugitive's `:Git`, `:Gclog`, `:Gdiffsplit` and `:Git difftool --name-status`. Native diff stays the default.
- Observe every [Tier-2 option](../../../docs/PRD.md#tier-2) independently. Transfer only LSP progress to Fidget when selected. Keep tool progress in Devon and diagnostics with one provider per rule. Missing native libraries must never trigger installation.
