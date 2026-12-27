# Feature Specification: Azalea v0.2 editor

**Feature Branch** `feat/v0.2-editor` · **Created** 2026-12-27 · **Status** Implemented and [verified locally](quickstart.md)

**Input** [v0.2 roadmap](../../docs/ROADMAP.md#v02) and [product requirements](../../docs/PRD.md#plugin-matrix). Preserve the v0.1 editor and reversible installation.

## User Scenarios & Testing

### User Story 1 - Read and select code offline (Priority: P1)

A remote developer prepares syntax support once and then works without compilers or a network connection. This makes source navigation independent of language servers.

**Independent test** Open C and C++ samples without parser build tools. Check visible syntax regions, folds and text selections.

1. **Given** prepared language assets, **when** reading a class and a function, **then** users can select a class, function or argument and still use native incremental selection.
2. **Given** incompatible replacement assets, **when** preparation fails, **then** the working set remains available. Plain reading still suppresses highlighting.

### User Story 2 - Edit real projects (Priority: P1)

A developer needs accurate completions immediately and control over how code is saved. Incorrect build flags or an unintended rewrite can invalidate the change.

**Independent test** Build C and C++ projects, one with a separate build directory, and verify a project-specific completion, diagnostic and file-local style.

1. **Given** a new project, **when** opening its first file, **then** completion support is negotiated at first contact and project symbols are offered after startup.
2. **Given** a trusted project override, **when** switching between projects, **then** each uses its own command and arguments, including an alternate server.
3. **Given** an unformatted file, **when** saving normally, **then** its spacing is preserved. Explicit formatting uses the file's style. Formatting on save requires opt-in.

### User Story 3 - Review and stage work (Priority: P2)

Contributors need to navigate, preview, stage and reset individual changes without losing their place or changing unrelated files.

**Independent test** Edit a tracked fixture, preview and stage a change, inspect its history and compare revisions.

1. **Given** multiple changes, **when** staging one, **then** other changes stay unstaged. Line attribution runs on request.
2. **Given** a large file, **when** opening it, **then** auxiliary Git decorations are deferred. Repository commands and native diffs remain available.

### User Story 4 - Choose optional capabilities (Priority: P2)

Users on constrained hosts need to choose individual enhancements without inheriting background jobs, competing controls or extra downloads.

**Independent test** Compare default, selective and fully enabled installations, then restore each. Check the [optional feature table](../../docs/PRD.md#tier-2) including the C++ header guard snippet.

1. **Given** defaults, **when** installing offline, **then** only the 16 core repositories are needed.
2. **Given** enabled enhancements, **when** invoking them, **then** progress, notifications, text objects, lists, formatting and diagnostics retain one owner per action. Missing native dependencies produce guidance.

### Edge Cases

- Missing, invalid or incompatible explicit commands stop that action without substituting another command. Project root names can contain spaces or pattern characters.
- Mismatched revisions, unloadable selected components and changed profiles fail before publication. Restore accepts previous foundation records.
- A missing parser, formatter, server or optional viewer leaves ordinary editing usable. Large buffers keep language support where available.

## Requirements

### Functional Requirements

- **FR-001** Separate preparation of compatible parser and query sets from editing. Validate both before use and retain the reading tier and plain mode.
- **FR-002** Respect trusted project and host executables in order, then verified managed tools when provisioned, then host discovery. Keep the global executable search path unchanged.
- **FR-003** Support default and alternate C/C++ servers, in-tree and separate compilation databases, first-contact completion and explicit single-owner formatting using the real filename.
- **FR-004** Provide hunk operations, repository history and native comparisons with on-demand blame.
- **FR-005** Deliver the entire [matrix](../../docs/PRD.md#plugin-matrix) through Tier 2. Disable all 12 optional repositories and four shared modules by default. Reserve four catalog repositories for v0.3.
- **FR-006** Verify each selected revision and loadability in isolation. Preserve existing SSH, prompt, progress, rollback and offline startup behavior. Report drift and absent tools passively.
- **FR-007** Provide paired user and contributor guides and repeatable offline, terminal, live project and timing evidence.

### Key Entities

The installation profile selects optional capabilities and trusted project commands. A syntax set pairs language artifacts with compatible queries. A project owns source files, build instructions and style settings. Each installation record identifies the paths to recover.

## Success Criteria

### Measurable Outcomes

- **SC-001** Both sample languages support highlighting, folding and six argument, function and class selections where applicable without build tools during editing.
- **SC-002** Both projects yield project-specific completions on the first session, respect local formatting and save unchanged by default. A broken binding invokes zero substitute commands.
- **SC-003** A selected change can be staged and reviewed independently. Each of 16 opt-ins has an activation path, with zero activated by default.
- **SC-004** All selected checkouts pass verification before publication, with zero automatic downloads during startup or editing. Health completes within five seconds on each target version.
- **SC-005** Record cold startup, warm startup, first picker and first language action separately. Report results and any unavailable scenarios for all three target versions.

## Assumptions

Linux x86-64 is the reference environment. Users provide trusted executables and build information. The [constitution](../../.specify/memory/constitution.md) principles I–VI and quality gates apply throughout. External catalog provisioning, authentication and release management remain separate.
