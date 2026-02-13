## MODIFIED Requirements

### Requirement: write-region saves buffer content to MTP device
`mtp-tramp-handle-write-region` SHALL accept START, END, FILENAME, APPEND, VISIT, LOCKNAME, and MUSTBENEW arguments. Before uploading, it SHALL check if the destination path exists in the cached path index. If the path exists, it SHALL call `mtp-backend-delete-file` with the existing object ID to remove the old file. Then it SHALL write the region between START and END to a temporary local file, resolve the destination parent directory path to an object ID and storage ID from the cached path index, call `mtp-backend-send-file` with the temp file path, parent ID, and storage ID, then clean up the temp file.

#### Scenario: Successful write-region to device
- **WHEN** `(write-region start end "/mtp::/Document/new.txt")` is called and `/Document` exists in the cache with object ID 5 and storage ID 65537
- **THEN** the region is written to a temp file, `mtp-backend-send-file` is called with the temp path, parent ID 5, and storage ID 65537, and the temp file is deleted afterward

#### Scenario: Destination parent directory does not exist
- **WHEN** `write-region` is called with a destination whose parent directory is not in the cache
- **THEN** a `file-error` is signaled indicating the parent directory does not exist

#### Scenario: Write to root directory
- **WHEN** `write-region` is called with destination `/mtp::/newfile.txt` (parent is root `/`)
- **THEN** parent ID 0 and the device's storage ID from the connection property are used

#### Scenario: Overwrite existing file during write-region
- **WHEN** `write-region` is called with destination `/mtp::/Document/existing.txt` and that path already exists in the cache with object ID 42
- **THEN** the handler calls `mtp-backend-delete-file` with object ID 42 before uploading the new version

### Requirement: copy-file handles local-to-device direction
`mtp-tramp-handle-copy-file` SHALL detect when the source file is a local path (not a Tramp remote path) and the destination is an MTP path. In this case, it SHALL check if the destination path exists in the cached path index. If it exists and OK-IF-ALREADY-EXISTS is non-nil, it SHALL call `mtp-backend-delete-file` with the existing object ID to remove the old file. Then it SHALL resolve the destination parent directory, call `mtp-backend-send-file` with the local source path, and invalidate the cache.

#### Scenario: Copy local file to device
- **WHEN** `(copy-file "/home/user/doc.pdf" "/mtp::/Document/doc.pdf")` is called
- **THEN** the handler calls `mtp-backend-send-file` with "/home/user/doc.pdf" as the local path, the parent ID of `/Document`, and its storage ID

#### Scenario: Destination already exists without ok-if-already-exists
- **WHEN** `copy-file` is called with a destination that already exists in the cache and OK-IF-ALREADY-EXISTS is nil
- **THEN** a `file-already-exists` error is signaled

#### Scenario: Destination already exists with ok-if-already-exists
- **WHEN** `copy-file` is called with a destination that already exists in the cache with object ID 50 and OK-IF-ALREADY-EXISTS is non-nil
- **THEN** the handler calls `mtp-backend-delete-file` with object ID 50 before uploading the new version
