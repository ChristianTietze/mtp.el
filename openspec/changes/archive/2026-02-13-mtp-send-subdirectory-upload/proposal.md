## Why

The stock `mtp-sendfile` from libmtp always uploads to root (hardcodes parent_id=0), breaking ALL uploads to non-root directories including write-region, copy-file (local-to-device), rename-file, and mtp-copy-to-device. Users cannot save files to subdirectories on their MTP devices.

## What Changes

- New C helper `tools/mtp-send.c` wrapping `LIBMTP_Send_File_From_File()` with proper parent_id and storage_id support
- Update `mtp-sendfile-program` defcustom default from `"mtp-sendfile"` to `"mtp-send"`
- Add `tools` Makefile target to compile the C helper
- Verify `mtp-backend-send-file` arg order matches new tool signature: `<local-file> <parent-id> <storage-id>`

## Capabilities

### New Capabilities

### Modified Capabilities
- `file-upload`: Extend to support uploading files to non-root directories by accepting parent_id and storage_id parameters

## Impact

- **Code**: `mtp-backend.el` (verify args), `mtp.el` (defcustom default), new `tools/mtp-send.c`, `Makefile` (new target)
- **Dependencies**: Requires libmtp dev headers/libs (already installed via `brew install libmtp`)
- **Tests**: Existing send-file tests in `test/mtp-test.el` should continue passing
- **Breaking**: None - this fixes broken functionality
