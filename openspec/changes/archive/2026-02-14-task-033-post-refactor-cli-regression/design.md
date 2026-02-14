## Context

TASK-030 refactored `mtp-backend.el`: existing CLI functions were renamed with `-cli` suffix (e.g., `mtp-backend-detect` became `mtp-backend-detect-cli`) and new dispatch functions were added that branch on `mtp-backend-type` via `pcase` (DD-03). TASK-031 updated 14 Tramp handlers in `mtp-tramp.el` to branch on `(mtp-tramp--module-backend-p v)`, adding module code paths while preserving CLI paths.

The existing test suite has 215 tests. Tests from TASK-003, 004, 007, 008, 009, 010, 012, 013, 014, 015 exercise CLI code paths. The TASK-030/031 module tests (e.g., `mtp-test-module-file-exists-p`, `mtp-test-module-write-region`) test the module path with mocked module functions. However, no existing test explicitly forces `mtp-backend-type` to `cli` and verifies the CLI dispatch path is reached at the handler level, nor does any test verify that both backend types reach distinctly different backend functions for the same handler call.

## Goals / Non-Goals

**Goals:**
- Confirm every existing ERT test passes unmodified after TASK-030/031 refactoring
- Add forced-backend tests that exercise each TASK-031-modified handler under both `(let ((mtp-backend-type 'cli)) ...)` and `(let ((mtp-backend-type 'module)) ...)`, verifying dispatch reaches the correct backend function
- Verify `make all` is green
- Verify no test was deleted or had assertions weakened during the refactor

**Non-Goals:**
- Testing module integration with real devices (covered by integration tests)
- Adding new feature tests beyond dispatch validation
- Modifying production code in `mtp-backend.el` or `mtp-tramp.el`
- Testing the three-tier rename strategy (already covered by `mtp-test-backend-three-tier-rename-logging`)

## Decisions

### Test structure: paired forced-backend tests per handler

Each handler modified in TASK-031 gets a test that forces `mtp-backend-type` to `cli` and verifies the CLI backend function is called, plus a test that forces `mtp-backend-type` to `module` and verifies the module dispatch path is taken. Tests use `cl-letf` to mock backend functions and set tracking variables (e.g., `cli-called`, `module-called`).

The alternative was a single parametric test with a loop over backend types. The paired approach was chosen because it produces clearer test names in ERT output, each test is independently runnable, and the mock setup differs significantly between CLI and module paths (CLI mocks `call-process` and uses cache; module mocks `tramp-get-connection-property` and uses resolve-path).

### CLI path tests reuse existing mock patterns

The CLI forced-backend tests follow the same `cl-letf` patterns established in TASK-008/009/012/013/014/015: mock `mtp-tramp-maybe-open-connection` to no-op, mock `tramp-get-connection-property` to return CLI cache structures (object-tree, path-index), and verify the correct `-cli` suffixed backend function or dispatch function is reached.

### Module path tests reuse TASK-031 mock patterns

The module forced-backend tests follow the `mtp-test-module-*` patterns from TASK-031: mock `tramp-get-connection-property` to return `'module` for `"mtp-backend-type"`, a fake handle for `"mtp-device-handle"`, and mock `mtp-backend-resolve-path` / `mtp-backend-list-dir` as needed.

### Assertion integrity check

The spec requires verifying "no test was deleted or had assertions removed during the refactor." This is validated by confirming the total test count is at least 215 (the pre-TASK-033 count) plus the new forced-backend tests. A dedicated meta-test counts `ert-deftest` forms.

## Risks / Trade-offs

- **Test duplication**: Forced-backend tests partially overlap with existing tests. Mitigation: The forced tests are focused narrowly on dispatch correctness (which function gets called), not on handler logic. They complement rather than duplicate existing tests.
- **Mock brittleness**: Mocking `tramp-get-connection-property` for both backend types couples tests to internal connection property names. Mitigation: These property names are stable API within the package, defined in SPEC.md Section 4.
- **Test count as proxy for assertion integrity**: Counting tests does not catch individual assertions removed within a test. Mitigation: This is a heuristic gate; the primary assurance comes from the forced-backend tests themselves covering every modified handler.
