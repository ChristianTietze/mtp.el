## Why

The dynamic module backend (`mtp-module.c`) has device lifecycle, directory listing, path resolution, metadata, and file transfer implemented (TASK-025 through TASK-028). It cannot yet delete objects, create directories, move objects between parents, or rename objects. These four mutation operations are required before the backend dispatch layer (TASK-030) can provide full parity with the CLI backend and enable the three-tier rename strategy.

## What Changes

- Add `mtp-module-delete` C function: wraps `LIBMTP_Delete_Object`, signals `file-error` on failure
- Add `mtp-module-mkdir` C function: wraps `LIBMTP_Create_Folder`, returns new folder ID, signals `file-error` if ID is 0
- Add `mtp-module-move` C function: wraps `LIBMTP_Move_Object`, signals `file-error` with message containing "MoveObject" or "not supported" so callers can distinguish unsupported operations from I/O errors
- Add `mtp-module-rename` C function: wraps `LIBMTP_Set_File_Name` or `LIBMTP_Set_Folder_Name` based on `is-dir` flag, signals `file-error` on failure
- Register all four functions in `emacs_module_init`
- Add integration ERT tests using verify-after-mutate pattern for all operations
- Add full lifecycle test: mkdir, verify present in parent listing, delete, verify gone from parent listing

## Capabilities

### New Capabilities

- `module-mutation-ops`: Delete, mkdir, move, and rename operations for the dynamic module backend, completing the module's write-side API surface

### Modified Capabilities


## Impact

- `mtp-module.c`: Four new static C functions plus registration in `emacs_module_init`
- `test/mtp-test.el`: New integration tests (require real device) for all four operations plus lifecycle test
- Unblocks TASK-030 (backend dispatch layer) which depends on TASK-029
- No changes to Elisp files (`mtp.el`, `mtp-tramp.el`, `mtp-backend.el`) — those are consumed by TASK-030
