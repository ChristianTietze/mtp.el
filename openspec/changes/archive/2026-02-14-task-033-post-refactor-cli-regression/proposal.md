## Why

TASK-030 renamed six CLI backend functions with `-cli` suffix and introduced a dispatch layer in `mtp-backend.el`. TASK-031 added module code paths to 14 Tramp handlers in `mtp-tramp.el`. Both tasks modified code that the existing 215 ERT tests exercise. Without explicit regression validation, refactoring could silently break CLI behavior, widen assertions, or delete test coverage. TASK-033 is the validation gate that confirms the refactored codebase is functionally identical to the pre-refactor state for all CLI operations (NFR-009).

## What Changes

- Add forced-backend ERT tests in `test/mtp-test.el` that run each TASK-031-modified handler once with `(let ((mtp-backend-type 'cli)) ...)` and once with `(let ((mtp-backend-type 'module)) ...)` (mocked), confirming both paths reach the correct backend function.
- Handlers covered: `file-attributes`, `file-exists-p`, `directory-files-and-attributes`, `file-name-all-completions`, `file-local-copy`, `write-region`, `copy-file`, `delete-file`, `delete-directory`, `make-directory`, `rename-file`, `file-system-info`, `maybe-open-connection`, `disconnect`.
- Verify that all existing tests pass unmodified (no test deleted, no assertion weakened).
- Verify `make all` passes.

## Capabilities

### New Capabilities
- `cli-regression-validation`: Forced-backend dual-path tests for every handler modified in TASK-031, ensuring dispatch correctness under both `cli` and `module` backend types

### Modified Capabilities

## Impact

- `test/mtp-test.el`: New forced-backend dual-path test cases added
- No changes to `mtp-backend.el`, `mtp-tramp.el`, or `mtp.el`
- This is a test-only change; production code is unmodified
