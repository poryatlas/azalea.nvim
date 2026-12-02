<p align="center">
  <img src="assets/icon.png" width="72" height="72" alt="Slowpoke Well">
</p>
<h1 align="center">Azalea.nvim</h1>
<p align="center">
  <strong>A native-first Neovim configuration and a catalog of tools with Neovim frontends.</strong>
</p>
<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a><br>
  <a href="docs/PRD.md">Product requirements</a> · <a href="docs/ROADMAP.md">Roadmap</a> · <a href="CONTRIBUTING.md">Contributing</a> · <a href="LICENSE">MIT License</a>
</p>

`poryatlas/azalea.nvim` takes its name from Azalea Town in Johto. The icon depicts Slowpoke Well. The project is in the specification and roadmap phase before `v0.1` implementation.

<a name="readme-design"></a>

## Project Design

1. **Native-first configuration.** Build from scratch on Neovim 0.12+ and standalone `folke/lazy.nvim`, with zero inheritance from third-party distributions. Prioritize C/C++ in a multi-language editor. Defaults include `mouse = ""`, copy-only OSC 52 over SSH with bidirectional access strictly opt-in, `autoformat = false`, and a responsive large-file reading tier. Bind executables explicitly and preserve the global `PATH`.
2. **External Neovim-frontend tools.** Use a pure-data, opt-in `tools.*` catalog for standalone plugins, native-terminal TUIs, and monorepo `subdir` clients. `install.sh --tools <id>` manages a tool's backend and external checkout outside the plugin manager's data directory. Tools own their credentials and domain logic. `:checkhealth azalea` probes health passively with timeouts and starts zero daemons.

<a name="readme-installation"></a>

## Planned Installation

| Invocation | Behavior |
| --- | --- |
| `sh install.sh --check` | Probe executable compatibility and inspect required bindings. |
| `sh install.sh --install` | Stage and verify a copy, back up the affected XDG config, data, state, and cache directories under a timestamped ID, then install. |
| `sh install.sh --install --symlink` | Use the same backup and verification process with a symlink to the selected configuration checkout. |
| `sh install.sh --restore <id>` | Restore the affected XDG directories from the selected backup. |
| `sh install.sh --tools <id>` | Explicitly provision a catalog tool. |

`lazy-lock.json` records the shipped plugin revisions. Fresh installations populate the selected repositories at their locked commits (without requiring Git >= 2.19 partial clones), or run `:Lazy restore` on populated checkouts against a disposable lock copy so the shipped lock stays read-only. Verify every selected repository's actual `HEAD` SHA and loadability against the original `lazy-lock.json`; unselected Tier-2 and Tier-3 entries may remain absent. Never invoke `nvim --headless "+Lazy! sync" +qa` during installation or updates. Ordinary startup uses zero network I/O with `install.missing = false` and `checker.enabled = false`. See the [installer contract](docs/PRD.md#installer-contract).

<a name="readme-platforms"></a>

## Neovim and Platform Support

The API floor is **Neovim >= 0.12.0** and the reference version is **0.12.6**. The reference follows the latest stable version jointly supported by the curated plugins. Official Linux x86-64 prebuilt Neovim requires `GLIBC_2.34`. Probe the selected Neovim executable first; if the prebuilt binary cannot run on an older-glibc Linux server (e.g., glibc 2.32), build a supported Neovim version from source and re-run `sh install.sh --check`. Note that `lazy.nvim`'s default partial-clone path requires Git >= 2.19, so `install.sh` uses a compatible checkout path on older Git hosts.

Official `tree-sitter-cli` binaries can require `GLIBC_2.35`–`GLIBC_2.39`, and official Neovim ships without a C++ parser. Build or stage compatible parsers and queries separately so day-to-day editing needs no `tree-sitter-cli`. See the [toolchain requirements](docs/PRD.md#toolchains).

<a name="readme-ui"></a>

## Base UI for Tool Controls

`poryatlas/devon.nvim` provides native layouts, trees, multilingual tables, streaming logs, live filters, and Cancel-default confirmation. Azalea's thin `lua/azalea/ui/` bridge configures Devon once, registers the Core `mini.input` and `fzf-lua` global prompts, and displays Devon's single-line progress in `mini.statusline`. Standalone clients use `require("devon")` directly and inherit the host's styling and progress integration when running inside Azalea. See the [Base UI contract](docs/PRD.md#base-ui) and [toolkit design](docs/UI_TOOLKIT_DESIGN.md).

<a name="readme-plugins"></a>

## Plugin Tiers and Local Settings

| Tier | Unique Git repositories | Default |
| --- | --- | --- |
| [Core](docs/PRD.md#tier-1) | 16 | Enabled. |
| [First-class opt-in](docs/PRD.md#tier-2) | 12 | Off. 4 same-repo `mini.nvim` modules are also opt-in. |
| [External tool catalog](docs/PRD.md#tier-3) | 4 | Off. Native-terminal TUIs and the monorepo packaging pattern add 0 repositories. |

The total is **32 unique Git plugin repositories**. Neovim built-ins, same-repo modules, Tree-sitter parser artifacts, and external CLIs are counted separately. Set `colorscheme`, `icon_style`, `autoformat`, `features.*`, `tools.*`, `toolchains`, and `projects` in the gitignored `lua/azalea/local.lua`. See the [local configuration schema](docs/PRD.md#local-configuration).

<a name="readme-roadmap"></a>

## Release Milestones

| Release | Focus |
| --- | --- |
| [v0.1](docs/ROADMAP.md#v01) | Installer, locked plugins, native editor, Base UI, core editing/navigation, health checks, and CI. |
| [v0.2](docs/ROADMAP.md#v02) | C/C++ intelligence, separate parser lifecycle, Git workflows, and Tier-2 modules. |
| [v0.3](docs/ROADMAP.md#v03) | Catalog installer, external frontends and TUIs, and a reference monorepo control client. |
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

[MIT License](LICENSE). Copyright 2026 Pory Atlas.
