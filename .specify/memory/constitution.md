# Azalea.nvim Constitution

## Core Principles

### I. Native-First Neovim 0.12+ & Zero Distribution Inheritance (NON-NEGOTIABLE)
Azalea.nvim is built from scratch on native **Neovim >= 0.12.0** (reference **0.12.6**) with standalone `folke/lazy.nvim` and zero inheritance from third-party distributions. Ordinary editor startup MUST perform zero network I/O (`install.missing = false`, `checker.enabled = false`). Defaults MUST target keyboard-only SSH (`mouse = ""`, copy-only OSC 52 with opt-in bidirectional queries, `autoformat = false`, responsive large-file reading tier, and explicit toolchain bindings that preserve global `PATH`). Experimental `vim._core.ui2` stays off until qualified.

### II. Reversible POSIX Provisioning & Immutable Shipped Lock (NON-NEGOTIABLE)
`install.sh` MUST remain POSIX `sh`, probe Neovim executable compatibility before modifying any installation, support staged copy (default) and explicit `--symlink`, and store timestamped reversible XDG backups outside the repository checkout (default `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`). Provisioning MUST populate selected locked repositories at their pinned commits (compatible with Git < 2.19) or run `:Lazy restore` only against a disposable copy of `lazy-lock.json`, verifying every selected `HEAD` SHA and plugin loadability against the original read-only `lazy-lock.json` while allowing unselected Tier-2 and Tier-3 entries to remain absent. Invoking `nvim --headless "+Lazy! sync" +qa` during installation or updates is strictly forbidden. Tree-sitter parser builds MUST remain decoupled from daily editing.

### III. Curated 3-Tier Matrix & Single Ownership (NON-NEGOTIABLE)
Preserve the curated **16 Core + 12 Tier-2 Opt-In (+ 4 same-repo `mini.nvim` modules) + 3 Tier-3 Catalog = 31 unique Git repositories** split defined in [docs/PRD.md](../../docs/PRD.md#plugin-matrix) and enforce the single-owner invariants in [docs/PRD.md](../../docs/PRD.md#local-configuration). Every Tier-2 and Tier-3 feature defaults to `false` in gitignored `lua/azalea/local.lua`. `nvim-lua/plenary.nvim`, external-tool credentials, and tool domain logic MUST stay strictly out of Core and Tier-2 modules.

### IV. Portable Base UI & Multilingual Correctness
Shared console UI under `lua/azalea/ui/` MUST follow [docs/PRD.md](../../docs/PRD.md#base-ui): `MunifTanjim/nui.nvim` pinned at `0.4.0` (`f535005e6ad1016383f24e39559833759453564e`) owns multi-pane layouts, trees (preserving state by backend ID and rebuilding fresh nodes), confirmation menus (Cancel preselected), and console-local asynchronous `NuiInput` filters (`on_change`); native text buffers own all dynamic multilingual tables (stable backend-ID rows, UTF-8 byte-range cell highlights, avoiding `NuiTable` multibyte corruption) and streaming logs; Core `mini.input` and `fzf-lua` (`register_ui_select({ no_hide = true })`) own global prompts; native `vim.notify` and a custom single-line `mini.statusline` segment own messages and progress. Standalone `clients/nvim/` packages MUST remain portable without coupling to Azalea, Catppuccin, `fzf-lua`, or `lazy.nvim`.

### V. Decoupled External-Tool Catalog & Trust Boundaries
External Neovim-frontend tools are declared in a pure-data catalog outside editor core and provisioned explicitly via `install.sh --tools <id>`. External monorepo checkouts MUST live outside `lazy.nvim`'s data directory, validate canonical `subdir` boundaries (rejecting traversal and escaping symlinks), verify `HEAD` against the declared pinned `commit`, and start zero daemons during editor startup or passive timeout-bounded `:checkhealth azalea` probes.

### VI. Tiered Verification & Clean-Room Hygiene (NON-NEGOTIABLE)
Every behavioral change MUST be verified deterministically and reported separately across three tiers: **Offline headless** (`0.12.0` and `0.12.6`, post-`VimEnter`, network-isolated), **PTY / OSC 52**, and **Live LSP / external frontend**, explicitly naming any unavailable checks or versions. Never commit local overrides, runtime state, installer backups, secrets, private identities, or machine-specific absolute paths. Format Lua with StyLua (2-space indentation, LF) and validate shell scripts with `sh -n`.

## Repository & Documentation Standards

- **Bilingual Parity**: Update English and Simplified Chinese pairs for `README`, `docs/PRD`, `docs/ROADMAP`, and `CONTRIBUTING` together, keeping sections, anchors, numbers, plugin names, and milestones aligned.
- **Git & Branching Discipline**: Develop on a dedicated topic branch or isolated `git worktree`; keep development and direct pushes off `main` and `master` (`AZALEA_ALLOW_MAIN=1` is reserved strictly for rare maintainer bootstrap or release maintenance, never branch deletion or force-pushing). Never force-push.
- **Commits & Identity**: Follow Conventional Commits 1.0 (<= 100 UTF-8 characters, <= 72 recommended) and validate both author and committer identities, respecting any effective `azalea.allowedEmailPattern`.
- **Shared Agent Skills**: Spec Kit skills under `.agents/skills/speckit-*/SKILL.md` are discovered natively by both Antigravity (`agy`) and Codex. Keep `specify integration status` clean with zero managed-file collisions.

## Governance

This constitution mirrors and enforces the non-negotiable rules in [AGENTS.md](../../AGENTS.md), [CONTRIBUTING.md](../../CONTRIBUTING.md), [docs/PRD.md](../../docs/PRD.md), and [docs/ROADMAP.md](../../docs/ROADMAP.md). Any plan, task list, or implementation that conflicts with these principles MUST be revised before execution, or the underlying repository specifications MUST be formally amended and reviewed first.

**Version**: 1.0.0 | **Ratified**: 2026-12-02 | **Last Amended**: 2026-12-02
