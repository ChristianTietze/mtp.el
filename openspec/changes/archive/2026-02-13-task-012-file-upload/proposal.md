## Why

Saving files to MTP devices from Emacs requires `write-region` and `copy-file` (local-to-device) Tramp handlers. Without these, `save-buffer` on any MTP-backed buffer fails, and `copy-file` from a local path to `/mtp::/...` does nothing. This is a prerequisite for all write-based workflows (editing text files on-device, copying PDFs to the Supernote).

## What Changes

- Add `mtp-backend-send-file` to `mtp-backend.el`: wraps `mtp-sendfile` CLI tool via `call-process` with `(local-path parent-id storage-id)` arguments, signals `file-error` on failure, returns `t` on success
- Implement `mtp-tramp-handle-write-region` in `mtp-tramp.el`: writes region to temp file, resolves destination parent directory to object ID and storage ID, calls `mtp-backend-send-file`, then invalidates cache (flush Tramp file properties for parent directory, re-run `mtp-backend-list-files`, rebuild object tree and path index)
- Implement `mtp-tramp-handle-copy-file` for the local-to-device direction: when source is local and destination is MTP, call `mtp-backend-send-file` directly with the local file path
- Add ERT tests for backend send-file and both Tramp handlers (success, failure, cache invalidation)

## Capabilities

### New Capabilities

- `file-upload`: Backend file upload via `mtp-sendfile` CLI tool, Tramp `write-region` handler for saving buffers to MTP devices, and `copy-file` handler for the local-to-device direction

### Modified Capabilities

## Impact

- `mtp-backend.el`: new public function `mtp-backend-send-file`
- `mtp-tramp.el`: replaces stub `mtp-tramp-handle-write-region` with working implementation; replaces stub `mtp-tramp-handle-copy-file` with local-to-device implementation
- `test/mtp-test.el`: new test cases for upload success/failure and cache invalidation
- Unlocks: `save-buffer` on MTP paths, `copy-file` from local to device, and downstream write operations including TASK-015 (rename/move)
