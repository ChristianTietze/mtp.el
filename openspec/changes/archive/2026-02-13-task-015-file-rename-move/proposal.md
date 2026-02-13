## Why

MTP devices lack native path-based rename/move. Dired's `R` command and programmatic `rename-file` calls currently hit a stub handler that does nothing. Without this, users cannot rename or move files on their MTP devices from Emacs, which is a core file management operation required for the Supernote workflow (FR-008).

## What Changes

- Add `mtp-backend-rename-file` to `mtp-backend.el` implementing copy+delete rename: download source to temp via `mtp-backend-get-file`, upload to destination parent via `mtp-backend-send-file`, delete source via `mtp-backend-delete-file`, clean up temp file. The function signature (`DEVICE SOURCE-ID DEST-PARENT-ID DEST-STORAGE-ID NEW-NAME`) is designed for the future bridge backend to implement `MoveObject` without changing the Tramp handler.
- Replace the stub `mtp-tramp-handle-rename-file` in `mtp-tramp.el` with a full implementation that resolves source and destination paths, calls the backend rename, and invalidates the cache. Cross-device renames (MTP-to-local or local-to-MTP) delegate to copy+delete at the Tramp level.
- Add ERT tests for same-directory rename, cross-directory move, and cross-device rename scenarios.

## Capabilities

### New Capabilities
- `file-rename`: Backend rename via copy+delete, Tramp rename-file handler with path resolution, cross-device support, and cache invalidation

### Modified Capabilities

## Impact

- `mtp-backend.el`: New `mtp-backend-rename-file` function added
- `mtp-tramp.el`: Existing stub `mtp-tramp-handle-rename-file` replaced with full implementation
- `test/mtp-test.el`: New test cases for rename scenarios
- Depends on existing `mtp-backend-get-file`, `mtp-backend-send-file`, `mtp-backend-delete-file` backend functions and the path resolution / cache infrastructure in `mtp-tramp.el`
