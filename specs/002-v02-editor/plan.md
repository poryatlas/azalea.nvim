# Implementation Plan for Azalea v0.2

**Branch** `feat/v0.2-editor` · 2026-12-27 · [Specification](spec.md)

## Summary

Expand the existing single manifest and reversible profile-aware installer. Deliver independent syntax preparation, native C/C++ editing, Git workflows and individually selectable Tier-2 integrations. Reuse the v0.1 runtime, test harness and Devon bridge.

## Technical Context

Lua for Neovim 0.12.0+, POSIX sh for installation, Python 3 and Lua for tests. The target is Linux x86-64 with glibc. Staging uses temporary XDG roots. Test 0.12.0, 0.12.6 and 0.13.0 without network access after preparing mirrors. Bound health to 5 seconds and time four user operations independently. No auth, distribution dependencies, implicit native downloads or global PATH changes.

## Constitution Check

Pre-design and post-design reviews against [constitution 1.2.0](../../.specify/memory/constitution.md) pass with no exceptions.

| Principle | Implementation gate |
| --- | --- |
| I | Native lifecycle, SSH defaults and reading tier remain covered in isolation. |
| II | Stage clean and actual profiles against immutable pins. Restore both record generations. Build parsers separately. |
| III | 16 Core, 12 optional repositories and four shared opt-ins. Use one owner per action. |
| IV | Keep Devon 0.2.1 and existing prompts. Route LSP progress to exactly one renderer. |
| V | Reserve all four catalog repositories including plenary and nui. No frontend activation. |
| VI | Separate headless, PTY and live evidence. Run formatter, hooks, Spec Kit checks and bilingual documentation checks on a topic branch. |

## Project Structure

### Documentation

[Research](research.md), [data model](data-model.md), [editor contracts](contracts/editor.md), [validation guide](quickstart.md) and [tasks](tasks.md) live next to this plan.

### Source Code

`install.sh`, `lazy-lock.json` and `lua/azalea/plugin_manifest.lua` define provisioning. `scripts/` prepares syntax assets. Put runtime integrations under `lua/azalea/` in `core/`, `plugins/`, `lang/`, `optional/` and `ui/`. Keep passive checks in `health.lua`. Extend `tests/` and the existing CI matrix. Update the four bilingual guide pairs together.
