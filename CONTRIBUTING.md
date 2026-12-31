<a name="contributing"></a>

# Contributing to azalea.nvim

**English** · [简体中文](CONTRIBUTING.zh-CN.md) · [Back to README](README.md)

<a name="contributing-hooks"></a>

## Local Git Hooks

Enable the hooks once per clone from the repository root.

```sh
git config --local core.hooksPath .githooks
```

- `.githooks/pre-commit` validates author and committer identities, runs `git diff --cached --check`, and checks the index for forbidden paths and secrets across staged additions and type changes (including encrypted PKCS#8 private keys).
- `.githooks/commit-msg` validates strict UTF-8 and enforces Conventional Commits 1.0 with a limit of 100 Unicode characters and a recommendation of 72. Prefixes `Merge `, `Revert `, `fixup! `, and `squash! ` skip the format check after passing UTF-8 and the 100-character limit.
- `.githooks/pre-push` blocks non-fast-forward updates (force-pushes) on all branches, blocks deletion of `refs/heads/main` and `refs/heads/master` unconditionally, and blocks direct pushes to `refs/heads/main` and `refs/heads/master`. Only rare maintainer bootstrap or release maintenance may use the exceptional `AZALEA_ALLOW_MAIN=1` hook override for fast-forward updates on `main` or `master`.

<a name="contributing-branches"></a>

## Topic Branches and Branch Protection

Develop on a dedicated topic branch or an isolated `git worktree` on a topic branch. Branch from `origin/main` and name the branch for the change, such as `feat/installer-restore`, `fix/ssh-clipboard`, or `docs/contributor-guide`. Open a pull request targeting `main`. Keep development and direct pushes off `main` and `master`, and never force-push.

After review and passing CI, use **Squash and merge** or **Rebase and merge**. Keep the resulting commit headers compliant with the commit convention below.

Protect `main` and `master` where present. Require pull requests with an approving review, passing CI, and a linear history. Disable force pushes and branch deletion, and apply the rules to administrators.

<a name="contributing-identity"></a>

## Author and Committer Identity

Set `user.name` and `user.email` to the identity you intend to publish. Use the repository host's private commit address if you prefer to keep your personal address private. The hook rejects empty or placeholder identities, `root`, and host-local or reserved placeholder addresses (`@localhost`, `.localhost`, `.localdomain`, `.local`, `.invalid`, and `@example.{com,org,net}`).

Use `includeIf` in `~/.gitconfig` to scope settings to your checkout. Replace the example path with the location of your clone.

```gitconfig
[includeIf "gitdir:~/src/azalea.nvim/"]
    path = ~/.gitconfig-azalea
```

Set your identity and optional `azalea.allowedEmailPattern` in the included file, or use `git config --local --edit` for per-clone settings. The hook uses the effective allowlist for both author and committer.

Check the effective identities before committing. SSH and GPG commit signing are optional.

```sh
git var GIT_AUTHOR_IDENT
git var GIT_COMMITTER_IDENT
```

<a name="contributing-files"></a>

## Local Files and Credentials

- Keep local overrides out of Git, including `lua/azalea/local.lua`, `azalea.local.*`, `*.local`, `*.local/`, `*.local.*`, and `*.local.*/`.
- Keep scratch files and generated state local, including `.nvimlog`, `*.log`, `nvim-pack-lock.json`, `.acceptance/`, `azalea-backups/`, `.backups/`, `state/`, `cache/`, `*.shada`, `*.shada.tmp.*`, `Session.vim`, swap files (`*.sw[a-p]`, `*~`), and installer backups (stored outside the checkout under `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`). Keep the shipped `lazy-lock.json` in Git.
- Keep `.env`, keys, and credentials out of Git. Use placeholders for machine-specific paths, private repositories, hostnames, and identities in docs, fixtures, and shared diagnostics.

The hook scans paths forced into the index and symlink-to-file type changes. It scans staged additions for private keys (including encrypted PKCS#8 keys), tokens, webhooks, and credentials embedded in URLs. CI runs secret scans first across the tracked tree and pull request commit ranges (including merge-resolution diffs against every parent).

Review the index before committing.

```sh
git status --short
git diff --cached --name-status
git diff --cached --check
git diff --cached
```

<a name="contributing-commits"></a>

## Commit Message Convention

Use Conventional Commits 1.0 with a short, imperative summary and an optional scope. The header may have at most 100 characters. Aim for 72 characters or fewer.

```text
fix(ssh): restore clipboard forwarding
```

| Type | Use |
| --- | --- |
| `feat` | Adds a feature. |
| `fix` | Fixes a defect. |
| `docs` | Changes documentation. |
| `refactor` | Restructures code while preserving behavior. |
| `test` | Adds or changes tests. |
| `perf` | Improves performance. |
| `build` | Changes the build or dependencies. |
| `ci` | Changes continuous integration. |
| `chore` | Handles routine maintenance. |
| `revert` | Reverts an earlier change. |

Suggested scopes include `core`, `ssh`, `largefile`, `lsp`, `lang`, `plugins`, `install`, `ui`, `catalog`, `frontend`, `lock`, `docs`, `ci`, and `repo`. Keep one logical change per commit. Mark breaking changes with `!` before the header colon or a `BREAKING CHANGE:` footer.

<a name="contributing-contracts"></a>

## Development Contracts

Keep changes within the [product requirements](docs/PRD.md) and [roadmap](docs/ROADMAP.md).

- Use native-first Neovim **>= 0.12.0**, reference **0.12.6**, and standalone `folke/lazy.nvim` without inheritance from third-party distributions. Set `install.missing = false` and `checker.enabled = false` for zero network I/O at ordinary startup.
- Verify `install.sh` staging and timestamped XDG backup and restore (stored outside the repository checkout). Probe Neovim executable compatibility before altering the installation. Populate selected locked repositories at their pinned commits (or run `:Lazy restore` against a disposable lock copy), verify every selected `HEAD` SHA and loadability against the original shipped `lazy-lock.json`, and allow unselected Tier-2 and Tier-3 entries to remain absent. Never run `nvim --headless "+Lazy! sync" +qa` during installation or updates. [Installer contract](docs/PRD.md#installer-contract)
- Preserve the [plugin tiers and single-owner rules](docs/PRD.md#local-configuration). Keep `autoformat = false`, bind executables explicitly without mutating global `PATH`, and keep Tier-2 and Tier-3 features off by default.
- Follow the [Base UI contract](docs/PRD.md#base-ui). Keep native console components in `poryatlas/devon.nvim` and host configuration in the thin `lua/azalea/ui/` bridge. Run the same console fixture standalone and inside Azalea with [Devon `v0.2.1` at the locked commit](docs/V0.1_RELEASE.md#devon). Verify that clients load Devon directly, check `devon.api_level >= 1`, and query required features with `devon.has(...)`. [Toolkit design](docs/UI_TOOLKIT_DESIGN.md)
- Exercise `v0.3` tree navigation with the pinned Devon version and the [reading shortcuts](README.md#readme-reading). Keep the default-off external catalog isolated. [Frontend contracts](docs/PRD.md#external-tools)

<a name="contributing-verification"></a>

## Verification and Bilingual Documentation

To reproduce a release, verify its tag and lockfile digest ([v0.1.0](docs/V0.1_RELEASE.md#release-record), [v0.2.0](docs/V0.2_RELEASE.md#release-record), [v0.3.0](docs/V0.3_RELEASE.md#release-record)). Use the [CI workflow](.github/workflows/ci.yml) from that checkout. From the repository root, run `stylua --check .` with StyLua 2.1.0 and two-space indentation. Run `sh -n` separately on `install.sh`, each `tests/*.sh` script and each POSIX hook. Unit tests need Neovim and Linux network namespaces and can run without plugin mirrors.

```sh
unshare -rn true && sh tests/run.sh --unit
```

For full verification, set `NVIM_0120`, `NVIM_0126` and `NVIM_0130` to absolute paths for Neovim `0.12.0` (minimum), `0.12.6` (reference) and `0.13.0` (compatibility). Export `AZALEA_PLUGIN_CACHE` as an absolute directory outside the checkout containing 28 bare mirrors named `<name>.git`. The installer also reads this variable. For optional online preparation, select a new cache path with an existing parent and run `"$NVIM_0120" --headless -u NONE -i NONE --noplugin -l tests/prepare.lua` separately. The tests isolate `NVIM_APPNAME` and XDG roots and check post-`VimEnter` behavior offline.

Also export `AZALEA_PARSER_CACHE` as a new absolute directory outside the checkout. With network access run `"$NVIM_0120" --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua --prepare` once. Building parsers requires tar and a C compiler. Live projects need CMake, C/C++ compilers, clangd and clang-format. Install ccls and ShellCheck for the additional scenarios.

The upgrade test uses Neovim `0.12.6`. Keep both the [v0.1.0](docs/V0.1_RELEASE.md#release-record) and [v0.2.0](docs/V0.2_RELEASE.md#release-record) commits in local Git history. The test exports each installer offline, checks rollback and verifies that a v0.2 profile and two-window session survive the change from Oil to the project tree.

```sh
(
  set -eu
  python3 tests/mirrors.py
  NVIM_BIN="$NVIM_0126" sh tests/upgrade.sh
  for bin in "$NVIM_0120" "$NVIM_0126" "$NVIM_0130"; do
    NVIM_BIN="$bin" sh tests/run.sh
    NVIM_BIN="$bin" sh tests/treesitter.sh
    NVIM_BIN="$bin" python3 tests/pty_osc52_spec.py
    NVIM_BIN="$bin" sh tests/smoke.sh startup project health
    NVIM_BIN="$bin" sh tests/timing.sh
    NVIM_BIN="$bin" unshare -rn -- sh tests/live.sh
  done
)
```

The timing script measures first use of the project tree and file preview, including the preview delay. With staged parsers it also measures a generated C++ outline (500 compact rows, 1,000 full rows, then reopening it unchanged) and the first redraw and last-line jump for a 100,000-line C file. Record the host and load. With `AZALEA_PARSER_CACHE` set, the PTY suite sends `G` as soon as the first line appears and measures time to the last line directly and through tmux. The live suite checks cross-file definition previews, grouped references and calls. Record unavailable call directions separately.

At 40 columns and 12 rows, press `p` in a floating outline and check that the selected source line is visible. Toggle the preview, close and reopen the outline quickly. Verify the selection and refresh with `r`. Press `<Space>cp` twice before the server replies. Expect one request and a focused preview. Try `Esc` and switching splits during lookup and check that a late result cannot take focus.

For UI changes, check a blank interactive start and `nvim .` separately. Verify that the first key both dismisses the hints and performs its normal action. In a narrow terminal without an icon font, check `<Space>?`, `Backspace`, `Esc` and the statusline. Verify that `nvim .` opens the project tree and `-` remains a motion unless `features.oil` is enabled. Also check a light colorscheme with a mismatched `background`, that the statusline uses explicit backgrounds without inherited reverse video in a 256-color terminal (for example with the `default` colorscheme), and whether a long Git branch name truncates before it crowds out the filename. Check all six mode colors in RGB and 256-color terminals, including mismatched `background` settings. Verify ASCII statusline labels, all four opt-in glyph styles, narrow-window fallback, and the welcome layout with both `ambiwidth` values. Resize through large, standard, compact, and hidden layouts, then confirm that the first key is preserved and the welcome screen stays dismissed.

Try `<Space>sl` with a modified file in a split and with a hidden draft. Check that no windows or options change, then save and retry. Dismiss a `K` hover with `Esc` before and after focusing it. Check `[Large]` when switching files and the relative path after renaming a file in Oil.

With automatic sessions enabled, visit one and then multiple files directly. Check that the snapshot is unchanged. Test both save orders and a blocked restore. Trigger conflicts in two drafts, use `j/k` in `<Space>fc`, close the diff and cancel a reload. Verify both drafts and disk files. Pass a literal `array[index]` search with a directory and filename filter to `Alt-x`. Check matching paths, unchanged files and Quickfix history. Repeat with a two-line selection and confirm indentation survives.

For a project switch, save two splits in one checkout and launch another checkout with explicit files. Restore the first project with `<Space>fp` and `s`. Save, restart and check `:ls` and `:args` for stray files or directory entries. At 40 columns, confirm that two conflicting files with the same basename can be distinguished by buffer number.

Opt in explicitly to live network or authenticated backend tests. Report commands, versions, and pass, fail, or unavailable results in the pull request. Include the reason for unavailable checks or versions.

| Verification tier | Coverage |
| --- | --- |
| Offline headless | Smoke and contract checks, including staged install and restore, locked plugin loading, navigation, and Base UI. Wait for the complete health buffer within the 5,000 ms budget on all versions. |
| PTY / OSC 52 | Check copy bytes, cached paste, absence of read queries, resize and terminal prompt input, completion and focus recovery directly and through tmux. Record real SSH transport separately. |
| Live LSP / external frontend | Record real CMake projects, clangd, ccls and clang-format. External frontends are outside this milestone. |

Update `README`, `docs/PRD`, `docs/ROADMAP`, and `CONTRIBUTING` with their `.zh-CN.md` counterparts in the same change. Align section order, stable anchors, numbers, plugin names, and milestones. Check all relative links and fragments. Keep UTF-8, final newlines, and clean whitespace. Use generic examples and placeholder paths.

Disclose vulnerabilities through the process in [SECURITY.md](SECURITY.md).

<a name="contributing-license"></a>

## Licensing

Copyright 2026 Pory Atlas. Contributions use the [MIT License](LICENSE).
