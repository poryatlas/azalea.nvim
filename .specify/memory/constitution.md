<!--
Sync Impact Report
- Version change: 1.1.0 -> 1.2.0 (MINOR: adopt the standalone Devon Base UI and expand the Tier-3 dependency boundary)
- Modified principles:
  - III. Curated 3-Tier Matrix & Single Ownership (32 Git repositories and both nui.nvim and plenary.nvim isolated to Tier 3)
  - IV. Portable Base UI & Multilingual Correctness (standalone Devon, one host setup call, capability checks, and explicit float borders)
- Added sections: None
- Removed sections: None
- Synchronized artifacts: AGENTS.md, bilingual README/PRD/ROADMAP/CONTRIBUTING, docs/UI_TOOLKIT_DESIGN.md, and the v0.1 foundation specification, plan, contracts, research, data model, quickstart, and tasks.
- Deferred prerequisite: Publish devon.nvim v0.1.0 and record its peeled commit SHA in research D1 and lazy-lock.json before Slice 2 lock provisioning.
- Note: Remove this temporary Sync Impact Report comment before committing `.specify/memory/constitution.md`.
-->

# Azalea.nvim Constitution

## Core Principles

### I. Native-First Neovim 0.12+ & Zero Distribution Inheritance (NON-NEGOTIABLE)

Azalea.nvim MUST be built from scratch on native **Neovim >= 0.12.0** (reference **0.12.6**) with standalone `folke/lazy.nvim` and zero inheritance from third-party distributions. Ordinary editor startup MUST perform zero network I/O (`install.missing = false`, `checker.enabled = false`). Default behavior MUST prioritize keyboard-only SSH (`mouse = ""`, copy-only OSC 52 with bidirectional queries strictly opt-in via `features.osc52_bidirectional = true`, `autoformat = false`, a responsive large-file reading tier, and explicit executable bindings that preserve global `PATH`). Experimental `vim._core.ui2` MUST remain off until qualified.

**Rationale**: Distribution layers introduce fragile implicit couplings, background auto-install retries, and opaque keymap/PATH overrides that fail unpredictably on restricted or older-glibc SSH servers.

### II. Reversible POSIX Provisioning & Immutable Shipped Lock (NON-NEGOTIABLE)

`install.sh` MUST remain POSIX `sh`, probe Neovim executable compatibility before altering any installation, default to staged copy with an explicit `--symlink` mode, and store timestamped reversible XDG backups outside the repository checkout (default `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`). Provisioning MUST populate selected repositories at their pinned commits from `lazy-lock.json` using a checkout path compatible with Git < 2.19 (or run `:Lazy restore` only against a disposable lock copy), verify every selected repository's actual `HEAD` SHA and loadability against the original read-only `lazy-lock.json` in staging, and allow unselected Tier-2 and Tier-3 entries to remain absent. Invoking `nvim --headless "+Lazy! sync" +qa` during installation or updates is strictly forbidden. Tree-sitter parser builds MUST remain decoupled from daily editing.

**Rationale**: `+Lazy! sync` can delete existing directories, advance past pinned commits, rewrite `lazy-lock.json`, and exit 0 after failed fetches; staging and read-only lock verification guarantee deterministic, lossless installs and rollbacks.

### III. Curated 3-Tier Matrix & Single Ownership (NON-NEGOTIABLE)

The repository MUST preserve **16 Core + 12 Tier-2 Opt-In + 4 Tier-3 Catalog = 32 unique Git repositories**, with four additional same-repo `mini.nvim` modules in Tier-2. Every Tier-2 and Tier-3 feature MUST default to `false` in gitignored `lua/azalea/local.lua`. Both `nvim-lua/plenary.nvim` and `MunifTanjim/nui.nvim` MUST be exclusive to Tier 3. External tools MUST own their credentials and domain logic. [Plugin matrix](../../docs/PRD.md#plugin-matrix) · [Single-owner invariants](../../docs/PRD.md#local-configuration)

**Rationale**: Bounding the dependency graph and assigning one owner per editor concern prevents keymap collisions, redundant redraw overhead over SSH, and transitive exposure to sunsetting libraries.

### IV. Portable Base UI & Multilingual Correctness

The standalone, zero-runtime-dependency `poryatlas/devon.nvim` MUST own native windows and responsive layouts, keyboard help, stable-ID trees, multilingual UTF-8 byte-range tables, bounded streaming logs, asynchronous live filters, Cancel-default confirmation, explicit yanking, and concurrent single-line progress. Azalea's thin `lua/azalea/ui/` host bridge MUST check `devon.api_level` and `devon.has(...)` and call `devon.setup()` once with semantic `Devon*` highlight links, icons, rounded borders, `g?` help, and the `mini.statusline` redraw callback. Core `mini.input` and `fzf-lua` (`register_ui_select({ no_hide = true })`) MUST own the global prompts. [Base UI contract](../../docs/PRD.md#base-ui) · [Toolkit design](../../docs/UI_TOOLKIT_DESIGN.md)

Global `vim.o.winborder` MUST stay at its unset default `""` for the locked `lazy.nvim` `v11.17.5` backdrop and optional Tier-3 `leetcode.nvim` layouts. Devon explicitly sets every float border, using `"rounded"` for visible floats in Azalea and `"none"` for structural containers. Standalone `clients/nvim/` packages MUST declare Devon as their UI dependency, call `require("devon")` directly, check capabilities, and namespace progress keys as `"<client>:<op>"`. Only the host may configure Devon. Clients MUST run with zero Azalea dependencies.

**Rationale**: Native buffers preserve UTF-8 text and byte-range highlighting, native `/` search, and copying. One setup call lets the same clients use standalone defaults or share the host's styling and progress.

### V. Decoupled External-Tool Catalog & Trust Boundaries

External Neovim-frontend tools MUST be declared in a pure-data catalog decoupled from editor core and provisioned explicitly through `install.sh --tools <id>`. External monorepo checkouts MUST reside outside `lazy.nvim`'s data directory, verify `HEAD` against the catalog's declared full `commit` SHA, and reject canonical `subdir` path traversal or escaping symlinks before mounting via `dir`. Editor startup and passive, timeout-bounded `:checkhealth azalea` probes MUST start zero daemons.

**Rationale**: Keeping external backends, credentials, and writable tool state outside editor core prevents untrusted or slow external tools from compromising editor security, startup latency, or plugin lock integrity.

### VI. Tiered Verification & Clean-Room Hygiene (NON-NEGOTIABLE)

Every behavioral change MUST be verified deterministically and reported separately across three tiers—**Offline headless** (`0.12.0` and `0.12.6`, post-`VimEnter`, network-isolated), **PTY / OSC 52**, and **Live LSP / external frontend**—explicitly stating any unavailable checks or Neovim versions. Contributors MUST keep local overrides, runtime state, installer backups, secrets, private identities, and machine-specific absolute paths out of Git.

**Rationale**: Separating deterministic offline checks from terminal and live-tool tests prevents unverified claims and protects contributor privacy and repository security.

## Technical & Platform Constraints

- **API Floor & Binary Compatibility**: Target **Neovim >= 0.12.0** (reference **0.12.6**). Code executed across both endpoints MUST use API spellings valid on `0.12.0` (e.g., `buffer` rather than `0.12.6`-only `buf` in `nvim_create_autocmd`, unless explicitly feature-detected). Probe Neovim executables first before recommending source builds on older-glibc Linux servers (e.g., glibc 2.32).
- **Colorscheme & Terminal Gating**: Keep `catppuccin/nvim` enabled when `colorscheme` is unset or selects any `catppuccin*` flavor, disable it automatically only for non-Catppuccin overrides, and apply RGB themes only after confirmed `termguicolors` (`VimEnter` or `OptionSet termguicolors`, explicitly loading the theme spec before `:colorscheme`), falling back cleanly to native `default`.
- **Single-Source Plugin Metadata**: Maintain repository identity (`name`, `repo`) in one pure-data manifest outside `lua/azalea/plugins/` so `lazy.nvim`'s directory importer and `install.sh` never drift or misparse metadata as a plugin spec.
- **Toolchains & Large Files**: Resolve executables in strict order—trusted `projects` override, declared `toolchains` host binding, verified managed artifact—without mutating global `PATH`. Apply the tunable large-file reading tier at **1 MiB** (`BufReadPre`) or **25,000 lines** (`BufReadPost`) while retaining filetype/highlighting/folds and providing an explicit plain-read command.
- **Forbidden Paths & Security**: Keep `local.lua`, `azalea.local.*`, `*.local`, `*.local/`, `*.local.*`, `*.local.*/`, `.nvimlog`, `*.log`, `nvim-pack-lock.json`, `.acceptance/`, `azalea-backups/`, `.backups/`, `state/`, `cache/`, `*.shada`, `*.shada.tmp.*`, `Session.vim`, `*.sw[a-p]`, `*~`, `.env`, keys, and tokens out of Git. Keep shipped `lazy-lock.json` in Git. Report vulnerabilities per [SECURITY.md](../../SECURITY.md).

## Development Workflow & Quality Gates

- **Topic Branches & Linear History**: Develop on a dedicated topic branch or isolated `git worktree` branched from `origin/main`. Keep development and direct pushes off `main` and `master` (`AZALEA_ALLOW_MAIN=1` is reserved strictly for rare maintainer bootstrap or release maintenance, never branch deletion or force-pushing). Force-pushes are forbidden on all branches.
- **Commits & Identity Hygiene**: Follow Conventional Commits 1.0 (strict valid UTF-8, <= 100 Unicode characters, <= 72 recommended) and verify both `GIT_AUTHOR_IDENT` and `GIT_COMMITTER_IDENT`, respecting any effective `azalea.allowedEmailPattern`.
- **Formatting & Automated Checks**: Format all tracked Lua files (including `clients/nvim/`) with StyLua (2-space indentation, Unix LF), validate POSIX shell scripts and hooks with `sh -n`, verify relative Markdown links and anchors, keep UTF-8 with trailing newlines and clean `git diff --check`, and ensure `specify integration status` reports `OK` with zero managed-file collisions.
- **Bilingual Documentation Parity**: Update English and Simplified Chinese pairs for `README`, `docs/PRD`, `docs/ROADMAP`, and `CONTRIBUTING` in the same change, keeping section order, explicit anchors, counts, plugin names, and milestones synchronized.
- **Shared Agent Skills**: Maintain Spec Kit skills under `.agents/skills/speckit-*/SKILL.md` so both Antigravity (`agy`) and Codex discover and execute them consistently without duplicate-manifest collisions.

## Governance

This constitution supersedes ad-hoc conventions and enforces the non-negotiable standards in [AGENTS.md](../../AGENTS.md), [CONTRIBUTING.md](../../CONTRIBUTING.md), [docs/PRD.md](../../docs/PRD.md), and [docs/ROADMAP.md](../../docs/ROADMAP.md).

- **Amendment Procedure**: Any change to this constitution MUST be proposed on a topic branch via pull request, include a clear rationale, keep dependent repository docs (`AGENTS.md`, `CONTRIBUTING*`, `docs/PRD*`, `docs/ROADMAP*`) synchronized when rules change, and remove the temporary top-of-file Sync Impact Report comment before committing.
- **Versioning Policy**: Constitution versions follow `MAJOR.MINOR.PATCH` semantic versioning—**MAJOR** for backward-incompatible principle removals or redefinitions, **MINOR** for newly added principles/sections or materially expanded governance requirements, and **PATCH** for non-semantic clarifications or wording fixes.
- **Compliance Review Expectations**: Every Spec Kit specification, plan, task list, and pull request MUST verify compliance with all six Core Principles and Quality Gates. Any exception or added complexity MUST be explicitly justified in writing before execution; unresolved constitution conflicts block implementation until either the artifact is corrected or the constitution is formally amended.

**Version**: 1.2.0 | **Ratified**: 2026-12-02 | **Last Amended**: 2026-12-02
