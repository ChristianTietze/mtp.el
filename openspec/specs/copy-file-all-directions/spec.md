# copy-file-all-directions Specification

## Purpose
TBD - created by archiving change task-016-copy-file-all-directions. Update Purpose after archive.
## Requirements
### Requirement: Device-to-local copy
`mtp-tramp-handle-copy-file` SHALL handle the case where FILENAME is an MTP path and NEWNAME is a local path. It SHALL resolve the source path to an object ID via the path-index, download the file to the local destination path via `mtp-backend-get-file`, and respect the OK-IF-ALREADY-EXISTS and KEEP-DATE arguments.

#### Scenario: Copy file from device to local filesystem
- **WHEN** `(copy-file "/mtp::/Document/file.pdf" "/tmp/file.pdf" t)` is called and `/Document/file.pdf` exists with object ID 42
- **THEN** the handler calls `mtp-backend-get-file` with object ID 42 and destination path "/tmp/file.pdf", and the file appears at "/tmp/file.pdf"

#### Scenario: Device-to-local source file does not exist
- **WHEN** `copy-file` is called with an MTP source path that does not exist in the path-index
- **THEN** the handler signals `file-missing`

#### Scenario: Device-to-local destination already exists without ok-if-already-exists
- **WHEN** `copy-file` is called with an MTP source and a local destination that already exists, and OK-IF-ALREADY-EXISTS is nil
- **THEN** the handler signals `file-already-exists`

#### Scenario: Device-to-local destination already exists with ok-if-already-exists
- **WHEN** `copy-file` is called with an MTP source and a local destination that already exists, and OK-IF-ALREADY-EXISTS is non-nil
- **THEN** the copy proceeds normally and the local file is overwritten

### Requirement: KEEP-DATE support for device-to-local copy
When KEEP-DATE is non-nil for a device-to-local copy, `mtp-tramp-handle-copy-file` SHALL set the destination file's modification time to match the source file's modification time from the MTP object cache.

#### Scenario: Copy with KEEP-DATE preserves modification time
- **WHEN** `(copy-file "/mtp::/Document/file.pdf" "/tmp/file.pdf" t t)` is called and the source file has mtime 1700000000
- **THEN** after the copy, the local file's modification time is set to the time corresponding to epoch 1700000000

#### Scenario: Copy without KEEP-DATE does not set modification time
- **WHEN** `(copy-file "/mtp::/Document/file.pdf" "/tmp/file.pdf" t nil)` is called
- **THEN** the local file's modification time is whatever the OS sets during file creation (not explicitly adjusted)

### Requirement: Device-to-device copy via temp file
`mtp-tramp-handle-copy-file` SHALL handle the case where both FILENAME and NEWNAME are MTP paths. It SHALL download the source to a temporary file via `mtp-backend-get-file`, upload the temp file to the destination parent via `mtp-backend-send-file`, and clean up the temp file. This SHALL work for both same-device and cross-device scenarios.

#### Scenario: Copy file between directories on same device
- **WHEN** `(copy-file "/mtp::/Document/file.pdf" "/mtp::/EXPORT/file.pdf" t)` is called and `/Document/file.pdf` exists with object ID 42 and `/EXPORT` has object ID 10 with storage ID 65537
- **THEN** the handler downloads object 42 to a temp file, uploads the temp file to parent ID 10 with storage ID 65537, cleans up the temp file, and rebuilds the cache

#### Scenario: Device-to-device destination already exists without ok-if-already-exists
- **WHEN** `copy-file` is called with both paths on MTP devices and the destination path already exists in the path-index, and OK-IF-ALREADY-EXISTS is nil
- **THEN** the handler signals `file-already-exists`

#### Scenario: Device-to-device temp file cleanup on failure
- **WHEN** `mtp-backend-send-file` signals `file-error` during a device-to-device copy
- **THEN** the temp file is deleted and the `file-error` is propagated

#### Scenario: Device-to-device temp file cleanup on success
- **WHEN** a device-to-device copy completes successfully
- **THEN** the temporary file used for download is deleted

### Requirement: Already-exists checking for local-to-device copy
The existing local-to-device branch SHALL continue to signal `file-already-exists` when the destination exists in the path-index and OK-IF-ALREADY-EXISTS is nil.

#### Scenario: Local-to-device already-exists error (existing behavior)
- **WHEN** `copy-file` is called with a local source and an MTP destination that already exists in the cache, and OK-IF-ALREADY-EXISTS is nil
- **THEN** the handler signals `file-already-exists`

### Requirement: Local-to-local fallback
When neither FILENAME nor NEWNAME is an MTP path, `mtp-tramp-handle-copy-file` SHALL delegate to `tramp-run-real-handler` for standard local-to-local copy.

#### Scenario: Both paths are local
- **WHEN** `copy-file` is called with two local paths through the MTP handler
- **THEN** the handler delegates to `tramp-run-real-handler` for `copy-file`

### Requirement: Cache invalidation after copy to device
After any copy that writes to an MTP device (local-to-device or device-to-device), the handler SHALL rebuild the full object cache by calling `mtp-tramp--refresh-cache`.

#### Scenario: Cache rebuilt after local-to-device copy
- **WHEN** a local-to-device copy completes successfully
- **THEN** `mtp-tramp--refresh-cache` is called, re-fetching the file listing and rebuilding object-tree, path-index, and root-objects

#### Scenario: Cache rebuilt after device-to-device copy
- **WHEN** a device-to-device copy completes successfully
- **THEN** `mtp-tramp--refresh-cache` is called for the destination device

