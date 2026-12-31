<h1 align="center" id="azaleanvim"><img src="assets/banner.webp" width="100%" alt="Azalea.nvim — Slowpoke peeks out of a stone well beneath flowering azaleas"></h1>
<p align="center">
  Azalea.nvim sets up Neovim for code navigation and Git over SSH.
</p>
<p align="center">
  <strong><a href="#readme-installation">Install</a></strong> · English · <a href="README.zh-CN.md">简体中文</a>
</p>

<a name="readme-installation"></a>

## Installation and Restore

On Linux x86-64, use Neovim `>= 0.12.0`, Git `>= 2.17`, `flock`, GNU coreutils, `find`, `awk`, `rg`, `fd`, and `fzf >= 0.36.0`. Run these commands outside your Neovim configuration and plugin directories. The separate app name `azalea-v02` keeps your default `nvim` configuration and the [`v0.1.0` installation](docs/V0.1_RELEASE.md#release-record) under `azalea` intact. Installation fetches plugins from GitHub by default. For offline installation, supply [local mirrors](CONTRIBUTING.md#contributing-verification).

To upgrade a copy installation in place, close the old instance and substitute its app name for `azalea-v02` throughout. The installer backs up the configuration and plugins it replaces. Keep the printed restore command. See [upgrade and rollback](docs/V0.2_RELEASE.md#upgrade) for details.

```sh
git clone --branch v0.2.0 --single-branch https://github.com/poryatlas/azalea.nvim.git azalea.nvim-v0.2.0 &&
  cd ./azalea.nvim-v0.2.0 &&
  export NVIM_APPNAME=azalea-v02 &&
  sh install.sh --check &&
  sh install.sh --install &&
  nvim .
```

Neovim opens the checkout in Oil. In a new terminal, run `NVIM_APPNAME=azalea-v02 nvim .` to browse the current directory. Run `:checkhealth azalea` inside Neovim. Press `<Space>?` for key mappings, `<Space>ff` to find files, or `<Space>fg` to search text.

| Invocation | Behavior |
| --- | --- |
| `sh install.sh --check` | Probe executables and required bindings without changing the live installation. |
| `sh install.sh --install` | Install a copy by default. Reinstalls keep the installed copy's `lua/azalea/local.lua` and exclude private settings from the source checkout. |
| `sh install.sh --install --symlink` | Link the configuration to this checkout and use its local settings. Check this mode first with `sh install.sh --check --symlink`. |
| `sh install.sh --restore <id>` | Use the restore command printed at installation with the same backup root to recover the recorded configuration and plugins. |

The `v0.2` installer verifies `HEAD` SHAs and loadability for all 16 Core repositories and the selected Tier-2 repositories against the read-only `lazy-lock.json` in staging. It then backs up the affected XDG configuration and plugin directories outside the checkout, by default under `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`. Installation and restore preserve live state and cache. Ordinary startup stays offline with `install.missing = false` and `checker.enabled = false`. Never invoke `nvim --headless "+Lazy! sync" +qa` during installation or updates. See the [installer contract](docs/PRD.md#installer-contract).

<a name="readme-design"></a>

## Project Design

Azalea.nvim [`v0.2.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.2.0) adds C/C++ intelligence, Git workflows and optional plugins for Linux x86-64. See the [release notes and test results](docs/V0.2_RELEASE.md).

1. **`v0.2` editor.** Azalea uses Neovim 0.12+ and standalone `folke/lazy.nvim` without inheriting a distribution. Defaults include `mouse = ""`, copy-only OSC 52 over SSH, `autoformat = false`, and a large-file reading mode. Tool bindings preserve the global `PATH`. `:checkhealth azalea` checks dependencies with timeouts and starts no daemons.
2. **Reading and editing.** The [development checkout](#readme-reading) adds keyboard navigation, on-demand previews and project search to the C/C++ and Git workflows.

<a name="readme-platforms"></a>

## Neovim and Platform Support

The API floor is **Neovim >= 0.12.0** and the reference version is **0.12.6**. You can also use **0.13.0**, which CI tests for compatibility. Official Linux x86-64 prebuilt Neovim requires `GLIBC_2.34`. Probe the selected Neovim executable first; if the prebuilt binary cannot run on an older-glibc Linux server (e.g., glibc 2.32), build a supported Neovim version from source and re-run `sh install.sh --check`. Note that `lazy.nvim`'s default partial-clone path requires Git >= 2.19, so `install.sh` uses a compatible checkout path on older Git hosts.

Official `tree-sitter-cli` binaries can require `GLIBC_2.35`–`GLIBC_2.39`, and official Neovim ships without a C++ parser. Build or stage compatible parsers and queries separately so day-to-day editing needs no `tree-sitter-cli`. See the [toolchain requirements](docs/PRD.md#toolchains).

<a name="readme-editor"></a>

## C/C++ and Git

After installing `v0.2`, keep the same `NVIM_APPNAME` and XDG environment. Run this separate step from the checkout with Git, tar and a C compiler (default `cc`). It fetches pinned grammar sources unless you supply an [offline cache](specs/002-v02-editor/quickstart.md).

```sh
nvim --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua
```

Restart to use the ABI-checked C and C++ parsers and queries. Select functions with `af`/`if`, classes with `ac`/`ic` and arguments with `aa`/`ia`. Native Visual `an`/`in` remain available. Rebuild after a query pin changes. A failed build preserves the last generation. Installer restore leaves parsers alone.

Provide `clangd`, `clang-format` and the project's `compile_commands.json`. Blink offers completions as you type. Use `<C-n>` and `<C-p>` to move, `<C-y>` to accept or `<C-e>` to cancel. Press `<Space>cf` for the current file's `.clang-format` style. Saving preserves spacing by default. Check missing bindings with `:checkhealth azalea`. Find the config directory with `:echo stdpath('config')`. This example in its `lua/azalea/local.lua` selects an out-of-tree build and two optional features.

```lua
return {
  features = { quicker = true, friendly_snippets = true },
  toolchains = { clang_format = "/usr/bin/clang-format" },
  projects = {
    ["~/src/example"] = {
      cpp_lsp = {
        server = "clangd",
        cmd = "/usr/bin/clangd",
        args = { "--compile-commands-dir=/path/to/build" },
      },
    },
  },
}
```

For ccls, replace the project's `cpp_lsp` with `{ server = "ccls", cmd = "/usr/bin/ccls", args = { "-v=-2" } }`. After enabling new repositories, rerun `sh install.sh --install` in the original mode (add `--symlink` for linked installs) and restart. The example enables an enhanced quickfix list and snippets including `#guard`. [All switches and manual prerequisites](docs/PRD.md#tier-2)

Move between hunks with `]c` and `[c`. Use `<Space>hp` to preview a hunk (`Esc` closes it), `<Space>hs` to stage, `<Space>hr` to reset and `<Space>hb` for line blame. Large and plain reads skip hunk signs. Use `:Git` for status, `:Gclog` for history, `:Gdiffsplit HEAD` for a native comparison and `:Git difftool --name-status` to list changes.

<a name="readme-reading"></a>

## Reading code in the v0.3 development checkout

The install example above uses the released `v0.2.0`. In this checkout, `nvim .` opens a read-only Devon tree. Press `l` to expand, `h` to collapse, `Enter` to open and `q` to close. Press `P` to pin the tree or outline and `Tab` to switch between them. Session saves omit sidebars.

| Task | Keys |
| --- | --- |
| Browse files or symbols | `<Space>e` opens the project tree. `<Space>co` opens the outline. `<Space>fs` searches symbols. |
| Read C/C++ | `<Space>ch` switches header and source. `<Space>cz` folds function bodies or restores previous folds with the C/C++ parsers installed. |
| Follow calls | `<Space>ci` lists callers, `<Space>cu` lists callees and `<Space>cl` resumes the last tree. Expand one branch at a time. |
| Jump or preview | `gd` uses LSP when available. `<Space>cm` finds implementations. Both jump to a single location and list multiple hits. `<Space>cp` previews a definition. Press again to focus it, even while waiting for the server. `Esc` cancels or closes the preview. |
| Inspect references | `<Space>cr` groups references by file even for a single hit. Use `p` to toggle preview. In reference and implementation lists, `Alt-q` sends a location or a whole file group to a new Quickfix list. `:colder` returns to the previous list. |
| Get back to a location | `<Space>fj` searches jumps, `<Space>fm` marks and `<Space>fo` recent files. `Ctrl-O` and `Ctrl-I` keep their native behavior. |
| Search the project | `<Space>fg` starts a regex search. Visual `<Space>fg` and Normal `<Space>fw` search literally. Use `g/` in the project tree to search a directory. `<Space>fh` recalls up to 30 searches per project for this process. |
| Preview replacements | `Alt-x` carries the current query, matching mode, directory and filters into Grug Far without writing files. `<Space>fr` or `<Space>sr` starts a fresh preview. |
| Revisit a project | `<Space>fp` lists recent projects. Use `f` to filter, `Enter` to open the tree, `s` to restore the newest session and `d` to remove only the history entry. |
| Review disk changes | `<Space>fc` or `:AzaleaChanges` lists unresolved conflicts first. Match the buffer number with `:ls` if two files have the same name. Press `d` for a native diff, then `q` on the disk side to return. `K` keeps the draft without writing. `r` asks before reloading. If a different version arrives during the read, the draft stays read-only for review. `q` leaves conflicts pending. |
| Find shortcuts | `<Space>?` shows groups. `<Space>fk` searches descriptions. |

In the outline, press `a` for compact or full detail, `p` in the floating view for a source preview and `r` to refresh. Reopening an unchanged outline can reuse the last Tree-sitter result. If a C++ header has an incomplete outline, check `:set filetype?`. Use `:setlocal filetype=cpp` when a `.h` file is detected as C, then reopen the outline. Set `navigation.gd = "native"` to keep Vim's `gd` and use `<Space>cd` for LSP definitions.

With staged parsers, C/C++ files marked `[Large]` use native syntax highlighting and indentation folds once they reach 100,000 lines or 8 MiB. You can edit immediately. `<Space>cz` scans for functions in the background and folds bodies that match the indentation. Press it again during the scan to cancel. Check `:setlocal shiftwidth?` if a body stays open. For fast read-only access, use `:AzaleaPlainRead file`.

In project search, press `Alt-d` to switch directories, `Alt-t` for filename patterns such as `*.cpp *.hpp`, `Alt-h` for hidden files, `Alt-i` for ignored files and `Alt-f` to follow symlinks. `Alt-r` switches between regex and literal matching. `Alt-q` exports selected results to Quickfix. History restores these settings. A new search starts with project defaults.

Auto-save and auto-restore are separate opt-ins. Visiting files directly leaves the project snapshot intact unless you restore a session. A bare interactive start can restore the newest session. `<Space>sl` always loads the manual save.

Set `features.oil = true` in [local settings](docs/PRD.md#local-configuration) to edit directories with `-`. Otherwise `-` retains its Vim motion. The existing plugin lock is unchanged.

<a name="readme-ui"></a>

## Base UI for Tool Controls

Start `nvim` without a file or directory to see the centered Azalea wordmark, flowering tree and stone well artwork, and shortcut hints. The first key dismisses the welcome screen and performs its usual action. The artwork uses standard Unicode with an ASCII fallback. Default statusline labels need no icon font. The statusline prioritizes filenames and flags, shortens long Git branches, and adapts to narrow windows. With `icon_style = "glyph"`, choose `powerline` (default), `slant`, `bubbles`, or `blocks` in `statusline.style`.

- Press `<Space>?` for project shortcuts grouped by task. Use `Backspace` to go up one level and `Esc` to close. Run `:WhichKey` for the full list.
- Save the project session with `<Space>ss` and restore it with `<Space>sl`. If a buffer has unsaved changes, Azalea names it and keeps the current layout. Save your work and try again.
- Press `K` on a symbol to see LSP documentation and `Esc` to close it. The statusline shows `[Large]` when large-file mode limits background work. This mode still allows editing.
- Press `<Space>tt` to open the shared terminal. To hide it and keep the shell running, press `Ctrl-\` then `Ctrl-N` to leave Terminal mode, followed by `<Space>tt`.

Azalea pins [`poryatlas/devon.nvim` `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1). This version preserves the first character typed immediately after opening a prompt from Terminal mode. Devon provides native layouts, trees, multilingual tables, streaming logs, live filters, and Cancel-default confirmation. Azalea's thin `lua/azalea/ui/` bridge configures Devon once, registers the Core `mini.input` and `fzf-lua` global prompts, and displays Devon's single-line progress in `mini.statusline`. Standalone clients use `require("devon")` directly and inherit the host's styling and progress integration when running inside Azalea. See the [Base UI contract](docs/PRD.md#base-ui) and [toolkit design](docs/UI_TOOLKIT_DESIGN.md).

<a name="readme-plugins"></a>

## Plugin Tiers and Local Settings

| Tier | Unique Git repositories | Default |
| --- | --- | --- |
| [Core](docs/PRD.md#tier-1) | 16 | Installed by default. The 9 pins from `v0.1` are unchanged. `v0.2` adds 7. |
| [First-class opt-in](docs/PRD.md#tier-2) | 12 | Off. 4 same-repo `mini.nvim` modules are also opt-in. |
| [External tool catalog](docs/PRD.md#tier-3) | 4 | Off. Native-terminal TUIs and the monorepo packaging pattern add 0 repositories. |

The existing matrix covers **32 unique Git plugin repositories**. The current lock covers 28. Tier-2 installation is opt-in. Tier 3 remains outside the v0.3 scope. Neovim built-ins, same-repo modules, Tree-sitter parser artifacts, and external CLIs are counted separately. Configure browsing, completion, key hints, sessions and toolchains in the gitignored `lua/azalea/local.lua`. See the [local configuration schema](docs/PRD.md#local-configuration).

<a name="readme-roadmap"></a>

## Release Milestones

| Release | Focus |
| --- | --- |
| [v0.1](docs/ROADMAP.md#v01) | Installer, locked plugins, native editor, Base UI, core editing/navigation, health checks, and CI. |
| [v0.2](docs/ROADMAP.md#v02) | C/C++ intelligence, separate parser lifecycle, Git workflows, and Tier-2 modules. |
| [v0.3](docs/ROADMAP.md#v03) | Keyboard navigation, lightweight project browsing, code reading and editing feedback. |
| [v1.0](docs/ROADMAP.md#v10) | Full multi-language coverage, platform and glibc qualification, calibrated budgets, and stable contracts. |
| [Future](docs/ROADMAP.md#future) | More platforms and catalog entries, and evaluation of Neovim `ui2` after it leaves experimental status. |

<a name="readme-contributing"></a>

## Documentation and Contributions

- [Product requirements](docs/PRD.md) · [简体中文](docs/PRD.zh-CN.md)
- [Roadmap](docs/ROADMAP.md) · [简体中文](docs/ROADMAP.zh-CN.md)
- [Contributing](CONTRIBUTING.md) · [简体中文](CONTRIBUTING.zh-CN.md)
- [Security policy](SECURITY.md) · [Repository guidelines](AGENTS.md)

Enable the Git hooks from the repository root.

```sh
git config --local core.hooksPath .githooks
```

<a name="readme-license"></a>

## License

The code is licensed under the [MIT License](LICENSE). Copyright 2026 Pory Atlas.

<img src="assets/icon.png" width="48" height="48" align="left" alt="Slowpoke Well and its slanted ladder">

`poryatlas/azalea.nvim` takes its name from Azalea Town in Johto. The banner and icon depict Slowpoke Well.

The banner is a compressed WebP version of the [original PNG by Pory Atlas](https://github.com/poryatlas/poryatlas/blob/fd65c8c0832ef86fd9b7f7397616969817ee696d/assets/banners/azalea.png). It preserves the full scene at 2172 × 724. The icon is a 1024 × 1024 PNG export of the [standard SVG](https://github.com/poryatlas/poryatlas/blob/faef3e520bc75c57fa13937e981eac817a015389/assets/azalea.svg), which keeps the well rim and slanted ladder distinct at 48 px.

Both images are [Pokémon fan art by Pory Atlas](https://github.com/poryatlas/poryatlas/blob/fd65c8c0832ef86fd9b7f7397616969817ee696d/docs/ARTWORK.md#credits). No official authorization is implied, and the MIT License does not cover third-party characters.
