## Why

MTP file deletion is required for basic Dired operations (pressing `D` to delete files and directories). Without `delete-file` and `delete-directory` handlers, users cannot remove files from their MTP devices through Emacs. This is also a prerequisite for `rename-file` (TASK-015), which implements rename as copy + delete.

## What Changes

- Add `mtp-backend-delete-file` in `mtp-backend.el` -- calls `mtp-delfile` CLI tool with an object ID, signals `file-error` on non-zero exit
- Implement `mtp-tramp-handle-delete-file` in `mtp-tramp.el` -- resolves path to object ID via path-index, calls backend delete, invalidates and rebuilds cache
- Implement `mtp-tramp-handle-delete-directory` in `mtp-tramp.el` -- for recursive deletion, collects all descendant objects depth-first from the object tree and deletes each via backend before deleting the directory itself; signals `file-error` if the directory does not exist or is non-empty without recursive flag
- Add ERT tests covering: single file deletion, empty directory deletion, recursive directory deletion, and error on nonexistent object

## Capabilities

### New Capabilities
- `file-deletion`: Backend delete function and Tramp delete-file/delete-directory handlers with cache invalidation and recursive directory support

### Modified Capabilities

## Impact

- `mtp-backend.el`: New function `mtp-backend-delete-file` wrapping `mtp-delfile` CLI tool
- `mtp-tramp.el`: Replace stub implementations of `mtp-tramp-handle-delete-file` and `mtp-tramp-handle-delete-directory` with working handlers
- `test/mtp-test.el`: New ERT tests for deletion scenarios
- Enables TASK-015 (file rename/move) which depends on delete functionality
- References: SPEC.md Sections 5.9, 5.11; Requirements FR-006, INT-005
