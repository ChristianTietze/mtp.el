---
name: spec-verification
description: >
  Verify OpenSpec change artifacts (proposal, design, delta spec, tasks) against
  the mtp.el SPEC.md overarching expectations. Use when reviewing or validating
  change artifacts before implementation, during artifact creation, or when a
  Haiku verification agent needs to check coherence between a change and the
  project specification. Covers architecture, naming, data schemas, technical
  constraints, coding conventions, and design decisions.
---

# Spec Verification — mtp.el

Verify that OpenSpec change artifacts are consistent with `docs/SPEC.md`.

## Procedure

1. Read the change artifacts (proposal, design, delta specs, tasks) from `openspec/changes/<name>/`
2. Apply the checklist below to each artifact
3. Report violations as CRITICAL (blocks implementation), WARNING (likely problem), or NOTE (minor divergence)

## Checklist

### Architecture (Section 2)

- [ ] Changes respect the dependency flow: `mtp.el → mtp-tramp.el → mtp-backend.el → CLI tools / mtp-module.c`
- [ ] Backend functions go in `mtp-backend.el`, Tramp handlers in `mtp-tramp.el`, commands/defcustom in `mtp.el`
- [ ] Module functions go in `mtp-module.c` (C) or `mtp-module.el` (Elisp shim)
- [ ] No upward dependencies (backend must not require tramp layer; tramp must not require mtp.el)

### Naming Conventions (Section 11.5)

- [ ] Public symbols use `mtp-` prefix
- [ ] Tramp internals use `mtp-tramp-` prefix
- [ ] Tramp handler functions use `mtp-tramp-handle-` prefix
- [ ] Backend dispatch functions use `mtp-backend-` prefix
- [ ] Module functions use `mtp-module-` prefix
- [ ] Private helpers use `mtp--` double-dash prefix
- [ ] C functions: `snake_case` for static, `mtp_module_` prefix for exported

### Data Schemas (Section 4.1)

- [ ] Device plists use keys: `:name :model :manufacturer :serial :bus :devnum :storage-id :storage-total :storage-free`
- [ ] Object plists use keys: `:id :name :size :type :parent-id :storage-id :mtime`
- [ ] Object `:type` is `file` or `folder` (symbol)
- [ ] Known device entries are `(SERIAL . (:name NAME :bookmarks ALIST-OR-NIL))`

### Technical Constraints

- [ ] MTP is object-handle-based — paths resolve to 32-bit IDs via cached tree (CLI) or direct query (module)
- [ ] One MTP session per device (CLI); multiple via user-ptr handles (module)
- [ ] Object handles are ephemeral across reconnections
- [ ] Rename = copy + delete for CLI backend; three-tier (MoveObject → SetObjectPropValue → copy+delete) for module (DD-04)
- [ ] File size declared before upload
- [ ] CLI cache: full `mtp-files` on first access, re-fetch on any write, reads from cache
- [ ] Module: no custom caching, Tramp file properties provide session cache (DD-12)
- [ ] Register `"mtp"` Tramp method only when `tramp-gvfs-enabled` is nil (DD-05)

### Coding Conventions (Section 11.5)

- [ ] No comments in source code
- [ ] `rx` for all regexp construction
- [ ] `file-error` for Tramp-visible errors, `user-error` for interactive errors
- [ ] `tramp-message` for debug/progress, never `message`
- [ ] All `defcustom` in `mtp.el` only
- [ ] No external Elisp dependencies
- [ ] No `tramp-skeleton-*` macros (Emacs 28.1 compat, DA-03)
- [ ] Minimum Emacs version: 28.1
- [ ] `pcase` or `cond` over nested `if`

### Design Decisions (Section 10)

- [ ] CLI backend as universal fallback (DD-01)
- [ ] Full re-fetch after writes for CLI (DD-02)
- [ ] Simple function dispatch via `pcase` on `mtp-backend-type`, not `cl-defgeneric` (DD-03)
- [ ] Default `tramp-handle-insert-directory` via `ls-lisp` (DD-06)
- [ ] Per-device bookmarks via known-devices registry (DD-07)
- [ ] ERT with `cl-letf` mocks, not Buttercup (DD-08)
- [ ] Init-directory isolation for make targets (DD-09)
- [ ] Module uses `user-ptr` for per-device handles, no global state (DD-13)

### Artifact-Specific Checks

**Proposal (proposal.md):**
- [ ] "What Changes" section references correct files per architecture
- [ ] New capabilities don't duplicate existing spec functionality
- [ ] Impact section accounts for all affected layers

**Design (design.md):**
- [ ] Decisions reference relevant spec sections or design decisions (DD-XX, DA-XX)
- [ ] Alternatives considered match spec's documented trade-offs where applicable
- [ ] Goals/Non-Goals respect task scope boundaries from spec Section 8

**Delta Spec (specs/\*/spec.md):**
- [ ] Requirements use correct error signal types (`file-error` vs `user-error`)
- [ ] Scenarios reference correct function prefixes
- [ ] Data schemas in scenarios match Section 4.1 entity definitions
- [ ] `call-process` patterns match backend conventions (program as first arg)

**Tasks (tasks.md):**
- [ ] Tasks follow TDD order: tests before implementation
- [ ] Validation step includes `make all` (or `make module` / `make check-module` for C changes)
- [ ] Task scope matches the change's stated goals/non-goals

## Severity Guide

| Severity | Meaning | Examples |
|----------|---------|---------|
| CRITICAL | Contradicts spec; would cause implementation failure | Wrong file for a function, wrong error signal type, broken dependency flow |
| WARNING | Diverges from spec conventions; likely causes `make all` failure | Wrong naming prefix, missing `rx` usage, defcustom in wrong file |
| NOTE | Minor inconsistency; implementation would work but diverges from patterns | Alternative considered not matching DD-XX, missing non-goal boundary |

## Output Format

```
## Verification: <change-name>

**Artifacts checked:** proposal, design, delta-spec, tasks
**Result:** PASS / FAIL (N critical, M warnings, K notes)

### CRITICAL
- [file:section] Description of violation → Expected per SPEC.md Section X

### WARNING
- [file:section] Description → Convention from Section X

### NOTE
- [file:section] Description → Pattern from DD-XX / DA-XX
```
