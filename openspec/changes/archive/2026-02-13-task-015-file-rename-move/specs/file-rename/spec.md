## ADDED Requirements

### Requirement: Backend rename via copy+delete
`mtp-backend-rename-file` SHALL accept program paths for getfile, sendfile, and delfile, a source object ID, a destination parent ID, a destination storage ID, and a new filename. It SHALL download the source object to a temporary file, rename the temp file to the new filename, upload the renamed temp file to the destination parent, delete the source object, and clean up the temp file. On success it SHALL return `t`. On any failure it SHALL clean up the temp file and propagate the error.

#### Scenario: Same-directory rename
- **WHEN** `mtp-backend-rename-file` is called with source ID 42, destination parent ID 5, storage ID 65537, and new name "renamed.pdf"
- **THEN** it downloads object 42 to a temp file, renames the temp file to "renamed.pdf", uploads via `mtp-backend-send-file` with parent ID 5 and storage ID 65537, deletes object 42 via `mtp-backend-delete-file`, and returns `t`

#### Scenario: Cross-directory move
- **WHEN** `mtp-backend-rename-file` is called with source ID 42 in parent 5, destination parent ID 10, storage ID 65537, and new name "moved.pdf"
- **THEN** it performs the same download-upload-delete sequence targeting parent ID 10, effectively moving the file to a different directory

#### Scenario: Temp file cleanup on upload failure
- **WHEN** `mtp-backend-send-file` signals `file-error` during the rename operation
- **THEN** the temp file is deleted and the `file-error` is propagated; the source object is NOT deleted (preserving the original)

#### Scenario: Temp file cleanup on success
- **WHEN** `mtp-backend-rename-file` completes successfully
- **THEN** the temporary file used for download is deleted

#### Scenario: Temp file renamed to match new name before upload
- **WHEN** `mtp-backend-rename-file` is called with new name "report.pdf"
- **THEN** the temp file is renamed to "report.pdf" in the temp directory before calling `mtp-backend-send-file`, so the uploaded file has the correct basename on the device

### Requirement: Tramp rename-file handler for MTP-to-MTP rename
`mtp-tramp-handle-rename-file` SHALL handle renames where both source and destination are MTP paths on the same device. It SHALL resolve the source path to an object ID, resolve the destination parent directory to a parent ID and storage ID, extract the new filename, call `mtp-backend-rename-file`, and rebuild the cache.

#### Scenario: Rename file in same directory
- **WHEN** `(rename-file "/mtp::/Document/old.pdf" "/mtp::/Document/new.pdf")` is called and `/Document/old.pdf` exists with object ID 42 and `/Document` has object ID 5 with storage ID 65537
- **THEN** the handler calls `mtp-backend-rename-file` with source ID 42, dest parent ID 5, storage ID 65537, new name "new.pdf", and then rebuilds the cache

#### Scenario: Move file to different directory
- **WHEN** `(rename-file "/mtp::/Document/file.pdf" "/mtp::/EXPORT/file.pdf")` is called and `/Document/file.pdf` exists with object ID 42 and `/EXPORT` has object ID 10 with storage ID 65537
- **THEN** the handler calls `mtp-backend-rename-file` with source ID 42, dest parent ID 10, storage ID 65537, new name "file.pdf", and then rebuilds the cache

#### Scenario: Source file does not exist
- **WHEN** `rename-file` is called with an MTP source path that does not exist in the path-index
- **THEN** the handler signals `file-missing`

#### Scenario: Destination parent does not exist
- **WHEN** `rename-file` is called with an MTP destination whose parent directory does not exist in the path-index
- **THEN** the handler signals `file-error` indicating the parent directory does not exist

#### Scenario: Destination already exists without ok-if-already-exists
- **WHEN** `rename-file` is called with a destination that already exists in the cache and `ok-if-already-exists` is nil
- **THEN** the handler signals `file-already-exists`

#### Scenario: Destination already exists with ok-if-already-exists
- **WHEN** `rename-file` is called with a destination that already exists in the cache and `ok-if-already-exists` is non-nil
- **THEN** the rename proceeds normally

#### Scenario: Destination parent is root
- **WHEN** `rename-file` is called with destination `/mtp::/newname.pdf` (parent is root `/`)
- **THEN** parent ID 0 and the device's storage ID from the connection property are used

### Requirement: Cross-device rename via copy+delete
`mtp-tramp-handle-rename-file` SHALL handle renames where one side is an MTP path and the other is a local path. It SHALL delegate to `copy-file` followed by `delete-file` rather than using the backend rename function.

#### Scenario: MTP-to-local rename
- **WHEN** `(rename-file "/mtp::/Document/file.pdf" "/tmp/file.pdf")` is called
- **THEN** the handler calls `copy-file` from the MTP source to the local destination, then calls `delete-file` on the MTP source

#### Scenario: Local-to-MTP rename
- **WHEN** `(rename-file "/tmp/file.pdf" "/mtp::/Document/file.pdf")` is called
- **THEN** the handler calls `copy-file` from the local source to the MTP destination, then calls `delete-file` on the local source

#### Scenario: Cross-device with ok-if-already-exists nil and destination exists
- **WHEN** `rename-file` is called cross-device and the destination already exists and `ok-if-already-exists` is nil
- **THEN** `file-already-exists` is signaled (by the underlying `copy-file` call)

### Requirement: Cache invalidation after rename
After a successful rename operation (MTP-to-MTP or cross-device involving MTP), the handler SHALL rebuild the full object cache by calling `mtp-tramp--refresh-cache`.

#### Scenario: Cache rebuilt after MTP-to-MTP rename
- **WHEN** a rename between two MTP paths completes successfully
- **THEN** `mtp-tramp--refresh-cache` is called exactly once, re-fetching the file listing and rebuilding object-tree, path-index, and root-objects

#### Scenario: Cache rebuilt after cross-device rename
- **WHEN** a cross-device rename involving an MTP path completes successfully
- **THEN** the MTP side's cache is rebuilt (via the underlying copy-file or delete-file handler, each of which calls `mtp-tramp--refresh-cache`)

### Requirement: Directory rename signals error
`mtp-tramp-handle-rename-file` SHALL signal `file-error` when the source path resolves to a directory object. Directory rename is not supported in the CLI backend.

#### Scenario: Attempt to rename a directory
- **WHEN** `rename-file` is called with an MTP source path that resolves to a directory object (`:type` is `dir`)
- **THEN** the handler signals `file-error` with a message indicating directory rename is not supported
