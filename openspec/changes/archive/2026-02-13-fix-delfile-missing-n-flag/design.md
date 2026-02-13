## Context

The `mtp-backend-delete-file` function in `mtp-backend.el` incorrectly calls the `mtp-delfile` CLI tool without the required `-n` flag. The correct CLI syntax is `mtp-delfile -n <fileid>`, but the current implementation passes only the object-id as a positional argument. This causes `mtp-delfile` to print its usage message and exit with an error code, breaking all deletion operations.

## Goals / Non-Goals

**Goals:**
- Fix the `call-process` invocation to include the `-n` flag before the object-id argument
- Update test mocks to expect the correct argument order
- Ensure all delete operations work: delete-file, delete-directory, rename-file

**Non-Goals:**
- Changing the overall delete architecture or caching strategy
- Modifying the `mtp-delfile` CLI tool itself
- Adding new delete-related features

## Decisions

### Decision: Add `-n` flag to call-process argument list

In `mtp-backend-delete-file`, change the `call-process` invocation from:
```elisp
(call-process program nil ... nil (number-to-string object-id))
```

to:
```elisp
(call-process program nil ... nil "-n" (number-to-string object-id))
```

**Rationale**: This matches the actual CLI interface requirements for `mtp-delfile`. The `-n` flag indicates the next argument is a numeric file/object ID.

**Alternatives considered**: None - this is the only correct invocation for the tool.

### Decision: Update test mocks to expect `-n` argument

All test cases that mock `call-process` for delete operations must be updated to expect the `-n` flag in the argument list.

**Rationale**: Tests must validate the correct CLI invocation. Without updating the mocks, tests would fail or would be testing the wrong behavior.

## Risks / Trade-offs

[No backwards compatibility risk] → The current implementation is broken and non-functional, so this fix has no compatibility concerns.

[Test coverage] → Existing tests already cover delete scenarios; they just need updated mocks to validate the correct CLI arguments.
