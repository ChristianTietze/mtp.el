## MODIFIED Requirements

### Requirement: Device-to-device copy via temp file
`mtp-tramp-handle-copy-file` SHALL handle the case where both FILENAME and NEWNAME are MTP paths. Before uploading, if the destination path exists in the cached path index and OK-IF-ALREADY-EXISTS is non-nil, it SHALL call `mtp-backend-delete-file` with the existing object ID to remove the old file. Then it SHALL download the source to a temporary file via `mtp-backend-get-file`, upload the temp file to the destination parent via `mtp-backend-send-file`, and clean up the temp file. This SHALL work for both same-device and cross-device scenarios.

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

#### Scenario: Device-to-device overwrite existing destination
- **WHEN** `copy-file` is called with both paths on MTP devices and the destination path already exists in the cache with object ID 55 and OK-IF-ALREADY-EXISTS is non-nil
- **THEN** the handler calls `mtp-backend-delete-file` with object ID 55 before uploading the new version
