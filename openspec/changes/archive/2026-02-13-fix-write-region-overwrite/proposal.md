## Why

MTP doesn't overwrite files — uploading creates new objects. When saving an edited buffer or copying a file to an MTP device, the code uploads the new content but never removes the existing file with the same name, creating duplicate files on the device.

## What Changes

- `mtp-tramp-handle-write-region`: Check if target path exists in path-index cache before upload; delete existing object if found
- `mtp-tramp-handle-copy-file`: Same check-and-delete logic for local-to-device and device-to-device copy paths when destination exists and `ok-if-already-exists` is non-nil
- Tests verifying that write-region and copy-file delete old objects before uploading new versions

## Capabilities

### New Capabilities

### Modified Capabilities

- `file-upload`: Add requirement to delete existing file at target path before uploading new version
- `copy-file-all-directions`: Add requirement to delete existing destination file before copy when destination exists

## Impact

- `mtp-tramp.el`: Two handler functions (`mtp-tramp-handle-write-region`, `mtp-tramp-handle-copy-file`)
- `test/mtp-test.el`: New tests for overwrite behavior
- Relies on `mtp-backend-delete-file` which now requires the `-n` flag (fixed in prior change)
