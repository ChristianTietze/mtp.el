## Why

The `mtp-backend-delete-file` function calls `mtp-delfile` without the required `-n` flag, causing all delete operations to fail with a usage error. The `mtp-delfile` CLI tool requires `-n <fileid>` syntax, but the current implementation only passes the object-id without the flag. This breaks delete-file, delete-directory, and the delete step in rename-file (which uses copy+delete).

## What Changes

- Add `-n` flag to `call-process` invocation in `mtp-backend-delete-file` before the object-id argument
- Update test mocks in `test/mtp-test.el` to expect the `-n` argument in delete-related tests

## Capabilities

### New Capabilities

None - this is a bug fix to existing functionality.

### Modified Capabilities

- `file-delete`: Fix CLI argument order to match `mtp-delfile` requirements

## Impact

- `mtp-backend.el`: `mtp-backend-delete-file` function
- `test/mtp-test.el`: Delete-related test mocks
- All delete operations now work correctly: delete-file, delete-directory, and rename-file (which depends on delete)
