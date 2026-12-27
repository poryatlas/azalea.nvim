# v0.2 validation guide

## Prepare inputs

Use a Linux x86-64 host with Git, tar, Python 3, util-linux, strace, tmux, fzf, fd, rg, CMake, C and C++ compilers, clangd and clang-format. Include ccls and ShellCheck to exercise their integrations. Set `NVIM_0120`, `NVIM_0126` and `NVIM_0130` to the absolute paths of the three Neovim executables. Run from the checkout root. Only the mirror and grammar preparation steps need network access.

```sh
scratch=$(mktemp -d)
export AZALEA_PLUGIN_CACHE="$scratch/plugins"
export AZALEA_PARSER_CACHE="$scratch/grammars"
"$NVIM_0120" --headless -u NONE -i NONE --noplugin -l tests/prepare.lua
python3 tests/mirrors.py
"$NVIM_0120" --headless -u NONE -i NONE --noplugin -l scripts/parsers.lua --prepare
```

Both caches must start as new absolute paths with existing parents outside the checkout. Reuse the populated caches for each run. For an offline installation, supply the plugin cache to the installer and leave `AZALEA_PARSER_CACHE` set for the [explicit parser build](../../README.md#readme-editor). The latter reads pinned grammar objects from the cache. Without that variable the build fetches the two sources directly.

Parser preparation reads the query files and grammar revisions from the locked Git objects. The build checks ABI compatibility and loads six query groups per language before publishing `current.json` in `stdpath("data")/azalea-parsers`. Restart the editor after publication. Keep the referenced `set.*` directory. Remove older generations manually only after editors using them have exited. If the query pins change, rebuild. Use `:checkhealth azalea` to diagnose a stale, missing or damaged generation.

## Run the matrix

The [contributor guide](../../CONTRIBUTING.md#contributing-verification) lists the exact three-version loop. The runners isolate HOME, XDG directories and NVIM_APPNAME. Use a scratch filesystem with enough disk space and inodes. Run one version at a time on small hosts.

| Command with NVIM_BIN exported | Evidence |
| --- | --- |
| `sh tests/run.sh` | Unit, installed Core, Base UI, standalone Devon, editor profiles, installer faults and recovery. Use `--editor` to run just the Git, language and opt-in suites. |
| `sh tests/upgrade.sh` | On Neovim 0.12.6, export the released v0.1.0 installer from local Git history. Upgrade from 9 to 16 plugins and restore both receipts in order. |
| `sh tests/treesitter.sh` | Separate builds, missing and damaged assets, rejected replacement, C and C++ without compilers, servers or a Tree-sitter CLI on the editing PATH. |
| `sh tests/smoke.sh startup oil health` | Network namespace and child process IP socket tracing for ordinary startup, opening a directory and checking health. |
| `python3 tests/pty_osc52_spec.py` | Direct and tmux PTY, copy bytes, cached paste, absence of clipboard queries, Devon resize, input and focus. |
| `sh tests/timing.sh` | Empty and reused application cache, plus the first result in the real file picker. |
| `unshare -rn -- sh tests/live.sh` | Build disposable CMake projects and check actual language clients, compiler flags, diagnostics, completion and formatting. |

The editor suite tests both module loading and plugin setup failures before publication, application-specific profiles and Git bindings. The live suite renames a buffer into an uncreated directory in a second project, rechecks the filetype and returns to the original project. Only the matching language client should be attached at each step.

The CodeDiff tests simulate explicit installation requests without downloading binaries. When changing its pin, recheck the four Git entry points and the command parser in `lua/azalea/optional/codediff_git.lua`. Verify that revision completion, including `history --base`, uses the selected repository even when the current working directory belongs to a different project. For Gitsigns, check that any flags enabled at the Git 2.17 compatibility floor still work on all supported versions.

When updating `render-markdown.nvim`, check the buffer state used by `lua/azalea/core/largefile.lua`. The pinned version treats a missing `enabled` field as disabled and writes a boolean on explicit toggles. The optional suite checks that a plain read restores a local override unless the user disables rendering again.

## Local evidence on 2026-12-27

Official Linux x86-64 Neovim archives ran on Ubuntu 26.04.1 under WSL2, glibc 2.43, Ryzen 9 3900X. The host used Git 2.53.0, fzf 0.67.0, fd 10.3.0, rg 16.0.0, CMake 4.2.3 and GCC 15.2.0. All three versions passed the following checks in disposable environments.

- **Offline headless.** Verified the original 9 pins plus 7 new Core repositories. Exercised 16, 17 and 28 selected repositories with copy and symlink installs, the default profile, each of 16 opt-ins separately, all enabled, and restore. Checked failure before publication, health within 5 seconds, Git index changes, preview, on-demand blame, status, history, native diff and the quickfix change list. Tracing found zero IP socket attempts in all nine startup scenarios. Separately, on 0.12.6, installed the v0.1 baseline from `fef532c`, upgraded, restored the 9-plugin installation and restored its original receipt.
- **Syntax and optional integrations.** Both parsers used ABI 15. Verified highlighting, folding, actual text selections, Markdown injection, large files, plain reading and recovery. Tested C++ `#guard` expansion, progress ownership, ShellCheck 0.11.0 and both missing and locally built CodeDiff 4.2.2 engines. Checked Mason's manual setup and unchanged PATH offline.
- **PTY and OSC 52.** Passed direct and tmux 3.6 tests, then repeated both through local OpenSSH 10.2p1 with a disposable loopback server and keys. Used `ssh -tt`, `TERM=xterm-256color`, `NVIM_NOTTYFAST=1`, `tmux-256color`, `set-clipboard on` and `xterm*:clipboard`. Each mode emitted the copy bytes and used the session cache without a read query. The loopback run was a separate transport check outside the standard runner.
- **Live language tools.** clangd and clang-format 21.1.8, ccls 0.20241108 with Clang 19.1.7. Tested C with an in-tree database, C++ with a separate build path, and C++ with `ccls -v=-2`. Observed Blink capabilities in the first initialize request, completion of a database-defined field, live diagnostics, discovery of the project's five-space style, unchanged default writes, manual formatting and opt-in save formatting. Repeated with staged parsers and verified local managed binaries. A changed digest blocked the binding.
- **Outside these runs.** No physical clipboard or separate remote host, online Mason registry operation, hosted CI or authenticated external frontends. Tier-3 provisioning belongs to v0.3.

### Timing samples

One run per version with the 16 Core repositories and staged parsers, measured in milliseconds. Cold and warm use Neovim's startup marker with empty and reused application caches. OS caches stayed intact. Other validation jobs ran concurrently. The picker measurement starts at the first files action and ends when the matching filename appears in the terminal. Language pairs measure from opening the file to the first document symbols and then to the first matching Blink item, both relative to opening. These observations carry no performance threshold.

| Neovim | Cold | Warm | Picker | clangd C symbols / completion | clangd C++ symbols / completion | ccls C++ symbols / completion |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 0.12.0 | 208.3 | 140.8 | 177.3 | 172.6 / 216.2 | 601.1 / 627.5 | 89.5 / 115.9 |
| 0.12.6 | 155.0 | 120.7 | 138.6 | 147.9 / 176.4 | 606.0 / 629.9 | 79.3 / 99.8 |
| 0.13.0 | 143.5 | 106.8 | 112.9 | 113.5 / 144.2 | 482.5 / 494.9 | 47.5 / 57.8 |
