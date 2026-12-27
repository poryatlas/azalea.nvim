# Tasks for Azalea v0.2

## Phase 1 — Setup

- [ ] T001 Check [spec](spec.md), [plan](plan.md), constitution I–VI, branch, ignore rules, temporary tools and pinned mirror inputs in tests/prepare.lua.

## Phase 2 — Foundation

- [ ] T002 Verify [Plugin.selection](data-model.md) in tests/mirrors.py and populate lua/azalea/plugin_manifest.lua and lazy-lock.json with 16 Core and 12 Tier-2 pins.
- [ ] T003 Exercise [Receipt.destinations](data-model.md) in tests/install_spec.sh and implement selected verification, publication and backward-compatible recovery in install.sh and lua/azalea/lazy.lua.

## Phase 3 — US1, offline syntax (P1)

Verify both languages with no runtime CLI, then test a rejected replacement.

- [ ] T004 [P] [US1] Cover staged and missing parsers, query loading and text selection in tests/treesitter.sh.
- [ ] T005 [US1] Validate [Syntax.revision](data-model.md) during explicit preparation in scripts/parsers.lua.
- [ ] T006 [US1] Activate syntax and text objects with large and plain buffer handling in lua/azalea/plugins/treesitter.lua and lua/azalea/treesitter.lua.

## Phase 4 — US2, C/C++ (P1)

Verify completion on first initialization and project-aware formatting in separate temporary projects.

- [ ] T007 [P] [US2] Exercise bindings and real projects in tests/language_spec.lua and tests/live.sh.
- [ ] T008 [US2] Resolve [Binding.command](data-model.md) in lua/azalea/config.lua and lua/azalea/core/toolchains.lua.
- [ ] T009 [US2] Configure native LSP, Blink, snippets and Conform in lua/azalea/plugins/language.lua.
- [ ] T010 [P] [US2] Route [Progress.key](data-model.md) through lua/azalea/ui/init.lua and show client count in lua/azalea/plugins/ui.lua.

## Phase 5 — US3, Git (P2)

Verify a staged hunk, unstaged changes, history and native diff in an isolated repository.

- [ ] T011 [P] [US3] Create Git scenarios in tests/git_spec.lua.
- [ ] T012 [US3] Bind Git consumers, hunk actions and large-file behavior in lua/azalea/plugins/git.lua.

## Phase 6 — US4, opt-ins (P2)

Check default, selective and fully enabled profiles plus recovery, native gating and header guard acceptance.

- [ ] T013 [P] [US4] Cover activation and ownership in tests/optional_spec.lua and tests/editor.sh.
- [ ] T014 [US4] Bind [Profile.features](data-model.md) for the 12 repositories and four modules in lua/azalea/plugins/optional.lua and lua/azalea/optional/mini.lua.
- [ ] T015 [US4] Gate manual native dependencies in lua/azalea/optional/native.lua and report drift, overrides and optional dependencies in lua/azalea/health.lua.

## Phase 7 — Verification and documentation

- [ ] T016 Extend .github/workflows/ci.yml, tests/run.sh and tests/smoke.sh. Record three-version offline, PTY, live and separate timing results in quickstart.md.
- [ ] T017 Update README.md, CONTRIBUTING.md, docs/PRD.md, docs/ROADMAP.md and all four .zh-CN.md pairs. Verify links, anchors, encoding, formatting, hooks and Spec Kit integration.

## Dependencies and implementation strategy

T001 → T002 → T003 establishes shared interfaces. US1 is the first independently usable increment. US1 parser fixtures, US2 real server fixtures, US3 hunk tests and US4 optional tests can run in parallel against the manifest while publication is integrated. Within each story implement and test against its contract, then run the integrated matrix after all four stories. US4's snippet and progress assertions depend on US2. All stories and quality gates are required for this milestone.
