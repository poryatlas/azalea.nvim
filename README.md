<p align="center">
  <img src="assets/icon.png" width="72" height="72" alt="Slowpoke Well">
</p>
<h1 align="center">Azalea.nvim</h1>
<p align="center">
  <strong>A native-first Neovim configuration for keyboard-driven editing over SSH.</strong>
</p>
<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a><br>
  <a href="docs/PRD.md">Product requirements</a> · <a href="docs/ROADMAP.md">Roadmap</a> · <a href="CONTRIBUTING.md">Contributing</a> · <a href="LICENSE">MIT License</a>
</p>

`poryatlas/azalea.nvim` takes its name from Azalea Town in Johto. The icon depicts Slowpoke Well. Azalea.nvim [`v0.1.0`](https://github.com/poryatlas/azalea.nvim/releases/tag/v0.1.0) is available for Linux x86-64. See the [release notes and test results](docs/V0.1_RELEASE.md).

<a name="readme-design"></a>

## Project Design

1. **`v0.1` editor.** Azalea uses Neovim 0.12+ and standalone `folke/lazy.nvim` without inheriting a distribution. Defaults include `mouse = ""`, copy-only OSC 52 over SSH, `autoformat = false`, and a large-file reading mode. Tool bindings preserve the global `PATH`. `:checkhealth azalea` checks dependencies with timeouts and starts no daemons.
2. **Later milestones.** `v0.2` targets C/C++ intelligence and Git workflows. The opt-in `tools.*` catalog and `install.sh --tools <id>` are planned for `v0.3`. External tools own their credentials and domain logic.

<a name="readme-installation"></a>

## Installation and Restore

Use Neovim `>= 0.12.0`, Git `>= 2.17`, `flock`, GNU coreutils, `find`, `awk`, `rg`, `fd`, and `fzf >= 0.36.0`. Run these commands outside your Neovim configuration and plugin directories. The separate app name `azalea` preserves your default `nvim` configuration. Installation fetches plugins from GitHub by default. For offline installation, supply [local mirrors](CONTRIBUTING.md#contributing-verification).

```sh
git clone --branch v0.1.0 --single-branch https://github.com/poryatlas/azalea.nvim.git &&
  cd ./azalea.nvim &&
  export NVIM_APPNAME=azalea &&
  sh install.sh --check &&
  sh install.sh --install &&
  nvim .
```

Run `:checkhealth azalea` inside Neovim. Press `<Space>?` for key mappings, `<Space>ff` to find files, or `<Space>fg` to search text. In a new terminal, start with `NVIM_APPNAME=azalea nvim .`.

| Invocation | Behavior |
| --- | --- |
| `sh install.sh --check` | Probe executables and required bindings without changing the live installation. |
| `sh install.sh --install` | Install a copy by default. Reinstalls keep the installed copy's `lua/azalea/local.lua` and exclude private settings from the source checkout. |
| `sh install.sh --install --symlink` | Link the configuration to this checkout and use its local settings. Check this mode first with `sh install.sh --check --symlink`. |
| `sh install.sh --restore <id>` | Use the restore command printed at installation with the same backup root to recover the recorded configuration and plugins. |

The installer verifies all 9 repositories' `HEAD` SHAs and loadability against the read-only `lazy-lock.json` in staging. It then backs up the affected XDG configuration and plugin directories outside the checkout, by default under `${XDG_STATE_HOME:-$HOME/.local/state}/azalea-backups/<id>`. Installation and restore preserve live state and cache. Ordinary startup stays offline with `install.missing = false` and `checker.enabled = false`. Never invoke `nvim --headless "+Lazy! sync" +qa` during installation or updates. See the [installer contract](docs/PRD.md#installer-contract).

<a name="readme-platforms"></a>

## Neovim and Platform Support

The API floor is **Neovim >= 0.12.0** and the reference version is **0.12.6**. CI also tests **0.13.0** for compatibility. Official Linux x86-64 prebuilt Neovim requires `GLIBC_2.34`. Probe the selected Neovim executable first; if the prebuilt binary cannot run on an older-glibc Linux server (e.g., glibc 2.32), build a supported Neovim version from source and re-run `sh install.sh --check`. Note that `lazy.nvim`'s default partial-clone path requires Git >= 2.19, so `install.sh` uses a compatible checkout path on older Git hosts.

Official `tree-sitter-cli` binaries can require `GLIBC_2.35`–`GLIBC_2.39`, and official Neovim ships without a C++ parser. Build or stage compatible parsers and queries separately so day-to-day editing needs no `tree-sitter-cli`. See the [toolchain requirements](docs/PRD.md#toolchains).

<a name="readme-ui"></a>

## Base UI for Tool Controls

Azalea pins [`poryatlas/devon.nvim` `v0.2.1`](https://github.com/poryatlas/devon.nvim/releases/tag/v0.2.1). This version preserves the first character typed immediately after opening a prompt from Terminal mode. Devon provides native layouts, trees, multilingual tables, streaming logs, live filters, and Cancel-default confirmation. Azalea's thin `lua/azalea/ui/` bridge configures Devon once, registers the Core `mini.input` and `fzf-lua` global prompts, and displays Devon's single-line progress in `mini.statusline`. Standalone clients use `require("devon")` directly and inherit the host's styling and progress integration when running inside Azalea. See the [Base UI contract](docs/PRD.md#base-ui) and [toolkit design](docs/UI_TOOLKIT_DESIGN.md).

<a name="readme-plugins"></a>

## Plugin Tiers and Local Settings

| Tier | Unique Git repositories | Default |
| --- | --- | --- |
| [Core](docs/PRD.md#tier-1) | 16 | 9 in `v0.1`, 7 more planned for `v0.2`. |
| [First-class opt-in](docs/PRD.md#tier-2) | 12 | Off. 4 same-repo `mini.nvim` modules are also opt-in. |
| [External tool catalog](docs/PRD.md#tier-3) | 4 | Off. Native-terminal TUIs and the monorepo packaging pattern add 0 repositories. |

The roadmap covers **32 unique Git plugin repositories**. Tier-2 and Tier-3 settings remain inactive in `v0.1`. Neovim built-ins, same-repo modules, Tree-sitter parser artifacts, and external CLIs are counted separately. Set `colorscheme`, `icon_style`, `autoformat`, `largefile`, `features.*`, `tools.*`, `toolchains`, and `projects` in the gitignored `lua/azalea/local.lua`. See the [local configuration schema](docs/PRD.md#local-configuration).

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
