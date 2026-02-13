## Why

MTP directory creation is required for the Dired `+` keybinding to create new folders on MTP devices. Without a working `make-directory` handler, users cannot organize files on their devices through Emacs. The current `mtp-tramp-handle-make-directory` is a stub that calls `ignore`. This also blocks any write workflow that needs to create intermediate directories (e.g., saving a file to a path where parent directories do not yet exist).

## What Changes

- Add `mtp-backend-make-directory` in `mtp-backend.el` -- calls `mtp-newfolder` CLI tool with args `(name parent-id storage-id)`, signals `file-error` on non-zero exit
- Implement `mtp-tramp-handle-make-directory` in `mtp-tramp.el` -- resolves parent path to object ID and storage ID, calls backend, invalidates and rebuilds cache. With PARENTS flag: walks path components and creates each missing intermediate directory. Signals `file-error` if parent does not exist (without PARENTS) or if directory name already exists
- Add ERT tests covering: single directory creation at root, creation inside subdirectory, nested creation with PARENTS, error when parent missing without PARENTS, error when name already exists

## Capabilities

### New Capabilities
- `directory-creation`: Backend make-directory function and Tramp make-directory handler with PARENTS support and cache invalidation

### Modified Capabilities

## Impact

- `mtp-backend.el`: New function `mtp-backend-make-directory` wrapping `mtp-newfolder` CLI tool
- `mtp-tramp.el`: Replace stub implementation of `mtp-tramp-handle-make-directory` with working handler
- `test/mtp-test.el`: New ERT tests for directory creation scenarios
- References: SPEC.md Sections 5.9, 5.11; Requirements FR-007, INT-006
