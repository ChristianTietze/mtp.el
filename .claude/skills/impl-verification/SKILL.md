---
name: impl-verification
description: >
  Verify that an OpenSpec change implementation is complete, testable, verifiable,
  and inspectable for the mtp.el project. Use when a Haiku verification agent
  needs to check that nothing was skipped during implementation of an openspec
  change — all tasks done, tests exist, make all passes, no stubs remain, error
  handling is wired up, and the code is ready to archive.
---

# Implementation Verification — mtp.el

Verify that an OpenSpec change was fully implemented with nothing skipped.

## Input

A change name from `openspec/changes/<name>/`. Read `tasks.md` and delta specs from `specs/*/spec.md`.

## Verification Steps

### 1. Task Completion

Read `tasks.md`. For each checkbox item:

- **Check**: Is the checkbox marked `[x]`?
- **Check**: Does the corresponding code exist? Search the codebase for the function, variable, or pattern named in the task.
- **Flag CRITICAL** if a task is checked but the code is missing (false completion).
- **Flag CRITICAL** if a task is unchecked.

### 2. No Stubs or Placeholders

Search the Elisp source files (`mtp.el`, `mtp-tramp.el`, `mtp-backend.el`) for:

- Functions that return `nil` with no logic (stub handlers)
- `(ignore ...)` calls where real behavior is expected
- `signal 'error` with generic messages instead of proper `file-error` / `user-error`

Search C source (`mtp-module.c`) for:
- Functions that return `NULL` or `Qnil` with no logic
- Commented-out blocks

**Flag CRITICAL** for any stub that a delta spec requirement says should have real behavior.

### 3. Test Coverage

For each requirement in `specs/*/spec.md`:

- **Check**: Does an ERT test exist in `test/mtp-test.el` covering this requirement?
- Match by function name: if the requirement specifies `mtp-backend-get-file`, search for `mtp-test-.*get-file`
- Match by scenario: if a scenario says "CLI tool exits with error", look for a test that mocks non-zero exit

**Flag WARNING** if a requirement has no corresponding test.
**Flag NOTE** if a scenario has no dedicated test (may be covered by a broader test).

### 4. Error Handling

For each function mentioned in the delta spec:

- **Check**: Does it signal the correct error type?
  - Backend functions (`mtp-backend-*`): `file-error` with stderr context
  - Tramp handlers (`mtp-tramp-handle-*`): `file-error` or `file-missing` per requirement
  - Interactive commands (`mtp-*` in `mtp.el`): `user-error`
- **Check**: Is error handling tested? Look for `(should-error ... :type 'file-error)` patterns.

**Flag WARNING** for missing error signal or wrong error type.

### 5. Convention Compliance

Quick scan of new/modified code:

- [ ] No comments added to source
- [ ] `rx` used for regexp (no raw `string-match` with literal patterns)
- [ ] `tramp-message` for logging, not `message`
- [ ] `defcustom` only in `mtp.el`
- [ ] Correct prefix for the file: `mtp-backend-` in backend, `mtp-tramp-handle-` for handlers, `mtp-module-` for module
- [ ] C code: no comments, `snake_case` statics, `mtp_module_` exports

**Flag WARNING** for convention violations.

### 6. Build Validation

Check for evidence that `make all` can pass:

- [ ] New functions have docstrings (checkdoc requirement)
- [ ] `declare-function` present for cross-file calls
- [ ] `require` or `declare-function` used, not bare symbol references to other packages
- [ ] For C changes: `make module` and `make check-module` targets account for new functions

**Flag WARNING** if missing docstrings or declarations.

### 7. Spec Checkbox Sync

Check `docs/SPEC.md` for the task(s) covered by this change:

- **Check**: Are the corresponding checkboxes in Section 8 marked `[x]`?
- **Flag NOTE** if spec checkboxes not updated.

## Output Format

```
## Implementation Verification: <change-name>

**Result:** PASS / FAIL
**Tasks:** X/Y complete
**Tests:** N tests found for M requirements
**Stubs:** None / List

### CRITICAL (must fix)
- Description → what's missing and where to add it

### WARNING (should fix)
- Description → expected pattern and what was found

### NOTE (minor)
- Description → convention or sync issue
```

## Severity Rules

- **CRITICAL**: Blocks archive. Incomplete task, missing function, stub where real behavior required.
- **WARNING**: Should fix before archive. Missing test, wrong error type, convention violation.
- **NOTE**: Acceptable to archive with. Spec checkbox not synced, minor pattern divergence.
