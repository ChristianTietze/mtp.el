## Why

`mtp-tramp-handle-copy-file` currently only handles the local-to-device direction (implemented in TASK-012). Device-to-local copy, device-to-device copy (same or different device), and KEEP-DATE support are missing. Without these, Dired `C` from an MTP device to local fails, and `copy-file` across MTP paths is unsupported. These are required for complete file management (FR-004, FR-005).

## What Changes

- Extend `mtp-tramp-handle-copy-file` in `mtp-tramp.el` to handle device-to-local direction by calling `mtp-backend-get-file` with the destination path, then optionally setting mtime when KEEP-DATE is non-nil.
- Add device-to-device direction (same or different device) by downloading to a temp file then uploading to the destination.
- Add KEEP-DATE support: after download, set local file mtime from the source file's modification time.
- Ensure `file-already-exists` is signaled when the destination exists and OK-IF-ALREADY-EXISTS is nil, for all directions.
- Add ERT tests for all copy directions, KEEP-DATE behavior, and already-exists error handling.

## Capabilities

### New Capabilities
- `copy-file-all-directions`: Device-to-local, device-to-device (same and cross-device) copy with KEEP-DATE support and already-exists checking across all direction combinations

### Modified Capabilities

## Impact

- `mtp-tramp.el`: Existing `mtp-tramp-handle-copy-file` rewritten to handle all four direction combinations instead of only local-to-device
- `test/mtp-test.el`: New test cases for device-to-local, device-to-device, and KEEP-DATE scenarios
- Depends on existing `mtp-backend-get-file` (TASK-009) and `mtp-backend-send-file` (TASK-012) backend functions and the path resolution / cache infrastructure in `mtp-tramp.el`
