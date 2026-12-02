# Repository Guidelines for Agents and Contributors

Read [CONTRIBUTING.md](CONTRIBUTING.md), [docs/PRD.md](docs/PRD.md), and
[docs/ROADMAP.md](docs/ROADMAP.md) before making changes.

## Non-Negotiable Rules

1. Develop on a dedicated topic branch or an isolated `git worktree` on a
   topic branch. Keep development and direct pushes off `main` and `master`
   (`AZALEA_ALLOW_MAIN=1` is reserved strictly for rare maintainer bootstrap or
   release maintenance, never branch deletion or force-pushing). Never
   force-push. Follow Conventional Commits 1.0 and verify both author and
   committer identities, respecting any effective `azalea.allowedEmailPattern`.
2. Keep overrides, runtime state, installer backups, and credentials out of Git.
   This includes `local.lua`, `azalea.local.*`, `*.local`, `*.local/`,
   `*.local.*`, `*.local.*/`, `.nvimlog`, `*.log`, `nvim-pack-lock.json`,
   `.acceptance/`, `azalea-backups/`, `.backups/`, `state/`, `cache/`,
   `*.shada`, `*.shada.tmp.*`, `Session.vim`, `*.sw[a-p]`, `*~`, and `.env`.
   Keep the shipped `lazy-lock.json` in Git. Use generic examples and
   placeholder paths in repository content.
3. Target native-first **Neovim >= 0.12.0**, reference **0.12.6**, with standalone
   `folke/lazy.nvim` and zero third-party distribution inheritance. Keep normal
   startup free of network I/O with `install.missing = false` and
   `checker.enabled = false`. Default to keyboard-only SSH with copy-only OSC 52,
   `autoformat = false`, and explicit toolchain bindings that preserve global
   `PATH`.
4. Keep `install.sh` POSIX, with staged copy or explicit symlink installation,
   executable compatibility probes, and reversible timestamped XDG backups stored
   outside the repository checkout. Populate selected locked repositories at
   their pinned commits (or run `:Lazy restore` against a disposable lock copy),
   verify every selected Git `HEAD` SHA and loadability against the original
   shipped `lazy-lock.json`, and allow unselected Tier-2 and Tier-3 entries to
   remain absent. Never invoke `nvim --headless "+Lazy! sync" +qa` during
   installation or updates. Separate parser builds from editing.
5. Preserve the [16 Core, 12 Tier-2, and 4 Tier-3 repository split](docs/PRD.md#plugin-matrix)
   and the [single-owner rules](docs/PRD.md#local-configuration). Follow the
   [Base UI contract](docs/PRD.md#base-ui) with `poryatlas/devon.nvim` and a thin
   `lua/azalea/ui/` host bridge. Keep the default-off external-tool catalog
   decoupled from editor core. Validate monorepo `subdir` boundaries and pinned
   external checkout commits. Isolate `plenary.nvim` and `nui.nvim` to Tier 3
   and keep credentials and tool domain logic with their external tools.
6. Update the English and Simplified Chinese pairs for `README`, `PRD`,
   `ROADMAP`, and `CONTRIBUTING` together. Align sections, anchors, numbers,
   plugin names, and milestones. Verify relative links and anchors, UTF-8,
   trailing newlines, and `git diff --check`. Report offline headless, PTY /
   OSC 52, and live LSP or external-frontend results separately and identify
   unavailable checks and Neovim versions.
