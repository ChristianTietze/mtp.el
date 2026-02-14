## Why

The Tramp handler layer (`mtp-tramp.el`) currently only supports the CLI backend path. All handlers use object-tree/path-index caches built from full file listings, and all write operations go through CLI program variables (`mtp-getfile-program`, etc.). The dispatch layer in `mtp-backend.el` (TASK-030) already provides module-aware wrappers (`mtp-backend-resolve-path`, `mtp-backend-list-dir`, `mtp-backend-get-file`, etc.), but the Tramp handlers do not call them. This task wires the module backend through every Tramp handler so that when `mtp-backend-type` is `module`, the persistent device connection is used for all file operations.

## What Changes

- `mtp-tramp-maybe-open-connection`: module path does detect -> open -> store device handle, storage-id, and `mtp-backend-type` as connection properties; skips full file listing / object tree build
- `mtp-tramp-handle-file-attributes`: module path uses `mtp-backend-resolve-path` to get object-id, then `mtp-module-get-metadata` or `mtp-backend-list-dir` to get attributes
- `mtp-tramp-handle-file-exists-p`: module path uses `mtp-backend-resolve-path` (returns nil when not found)
- `mtp-tramp-handle-directory-files-and-attributes`: module path uses `mtp-backend-list-dir` for children
- `mtp-tramp-handle-file-name-all-completions`: module path uses `mtp-backend-list-dir` for children
- `mtp-tramp-handle-file-local-copy`: module path uses `mtp-backend-get-file` with device handle
- `mtp-tramp-handle-write-region`: module path uses `mtp-backend-send-file` and `mtp-backend-delete-file` with device handle
- `mtp-tramp-handle-copy-file`: module path uses dispatch functions with device handle
- `mtp-tramp-handle-delete-file`: module path uses `mtp-backend-delete-file` with device handle
- `mtp-tramp-handle-delete-directory`: module path uses `mtp-backend-delete-file` and `mtp-backend-list-dir` for recursive deletion
- `mtp-tramp-handle-make-directory`: module path uses `mtp-backend-make-directory` with device handle
- `mtp-tramp-handle-rename-file`: module path uses `mtp-backend-rename-file` with device handle
- `mtp-tramp-handle-file-system-info`: module path calls `mtp-module-storage-info` for live storage query
- `mtp-disconnect` (in `mtp.el`): gains `mtp-backend-close` call when backend is module
- `mtp-tramp--refresh-cache`: module path is a no-op (no object tree to rebuild)
- All existing CLI code paths remain completely unchanged

## Capabilities

### New Capabilities
- `tramp-module-dispatch`: Tramp handler layer routing to module backend via dispatch functions, connection open/close lifecycle for module, and per-handler backend branching

### Modified Capabilities

## Impact

- `mtp-tramp.el`: every custom handler gains a backend type check and module code path
- `mtp.el`: `mtp-disconnect` gains module handle cleanup
- `test/mtp-test.el`: new ERT tests with mocked module functions for the module code path
- No changes to `mtp-backend.el` or `mtp-module.c`
- CLI tests continue to pass unchanged
