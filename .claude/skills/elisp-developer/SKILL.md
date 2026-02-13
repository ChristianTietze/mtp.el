---
name: elisp-developer
description: >
  Emacs Lisp developer guidance for mtp.el, a Tramp-based MTP device access
  package for macOS. Use when implementing spec tasks, writing ERT tests,
  adding Tramp handlers, working on mtp-backend.el / mtp-tramp.el / mtp.el,
  or running the TDD cycle. Provides workflow, architecture, testing patterns,
  code conventions, and validation rules.
---

# Emacs Lisp Developer — mtp.el

Work from `docs/SPEC.md` and follow `tramp-adb.el` as the reference implementation.

## Workflow

Work on one spec task at a time, in dependency order per Section 8.3 of the spec.

### TDD Cycle

For every task that adds or changes behavior:

1. **Read the spec task** — understand acceptance criteria, files, dependencies.
2. **Write failing tests first** — add ERT tests to `test/mtp-test.el`. Mock at the `call-process` boundary using `cl-letf`. Use fixture data from `test/fixtures/`.
3. **Run tests, confirm they fail** — `make test`.
4. **Implement the minimum code** to make tests pass.
5. **Run `make all`** (compile + lint + test). All three must pass.
6. **Commit** the working increment.

If a task is pure scaffolding with no testable behavior, write the code, verify `make all` passes, and commit.

### Commits

Atomic, logical commits. Good boundaries:

- Tests for a new feature (before implementation)
- Implementation that makes those tests pass
- A self-contained sub-unit within a larger task

Each commit must pass `make all`. Use conventional commit messages:

```
feat: implement mtp-backend-detect parsing
test: add ERT tests for mtp-detect output parsing
fix: handle empty device list in mtp-backend-detect
refactor: extract path resolution into mtp-tramp-resolve-path
build: add test fixtures for mtp-detect output
```

### Spec Checkbox Tracking

After completing a task, tick off completed checkboxes in `docs/SPEC.md` (`- [ ]` → `- [x]`). Commit the spec update alongside the implementation.

## Architecture

Three files with strict dependency flow:

```
mtp.el → mtp-tramp.el → mtp-backend.el → libmtp CLI tools
```

- **mtp-backend.el** — `call-process` wrappers, `rx`-based parsing, dependency check. Prefix: `mtp-backend-`.
- **mtp-tramp.el** — Tramp method registration, handler alist, object tree cache, path-to-ID resolution, connection lifecycle. Prefix: `mtp-tramp-handle-` for handlers, `mtp-tramp-` for internals.
- **mtp.el** — Interactive commands, `defcustom`, `defgroup`, device registry. Prefix: `mtp-`.

Reference implementation: `/opt/homebrew/Cellar/emacs-plus@30/30.2/share/emacs/30.2/lisp/net/tramp-adb.el`

## Testing

- Framework: ERT with `cl-letf` mocking at `call-process` boundary
- Fixtures: `test/fixtures/` — real CLI output
- Test prefix: `mtp-test-`
- Run all: `make test`
- Run one group: `emacs --batch --init-directory=dev -l ert -l test/mtp-test.el --eval '(ert-run-tests-batch-and-exit "^mtp-test-parse-detect")'`

Mock pattern:

```elisp
(cl-letf (((symbol-function 'call-process)
           (lambda (program &rest args)
             (insert fixture-data)
             0)))
  (should (equal (mtp-backend-detect) expected-devices)))
```

## Code Conventions

- Do NOT add comments to source code
- Use `rx` for all regexp construction
- Signal `file-error` for Tramp-visible errors, `user-error` for interactive command errors
- Use `tramp-message` for debug/progress output, never `message`
- All `defcustom` in `mtp.el` only
- Private helpers use `mtp--` double-dash prefix
- No external Elisp dependencies
- No `tramp-skeleton-*` macros — manual handler boilerplate for Emacs 28.1 compat
- No `transient` in MVP
- Minimum Emacs version: 28.1

## Validation

After every task:

```sh
make all    # compile + lint + test — all three must pass
```

- Byte-compilation: zero warnings (`byte-compile-error-on-warn`)
- `package-lint` and `checkdoc`: zero issues
- All ERT tests must pass

## Key Technical Details

- MTP is object-handle-based: paths resolve to 32-bit object IDs via cached object tree
- One MTP session per device at a time
- Object handles are ephemeral across reconnections
- Rename = copy + delete (`MoveObject` unsupported on most devices)
- File size must be declared before upload
- Cache: full `mtp-files` listing on first access, re-fetch on any write, reads from cache
- Register as `"mtp"` Tramp method only when `tramp-gvfs-enabled` is nil
