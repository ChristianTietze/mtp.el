## ADDED Requirements

### Requirement: Backend uploads file by parent ID and storage ID
`mtp-backend-send-file` SHALL accept a program path, a local file path, an integer parent ID, and an integer storage ID. It SHALL invoke the program via `call-process` with the local path, parent ID (as string), and storage ID (as string) as positional arguments. On zero exit status, it SHALL return `t`. On non-zero exit status, it SHALL signal `file-error` with the stderr output included in the error message.

#### Scenario: Successful file upload
- **WHEN** `mtp-backend-send-file` is called with a valid program, local path "/tmp/new.txt", parent ID 5, and storage ID 65537
- **THEN** the program is invoked as `(call-process program nil (buffer stderr-file) nil "/tmp/new.txt" "5" "65537")` and the function returns `t`

#### Scenario: CLI tool exits with error
- **WHEN** `mtp-backend-send-file` is called and the program exits with non-zero status
- **THEN** a `file-error` is signaled containing the stderr output from the program

#### Scenario: Integer arguments are converted to strings
- **WHEN** `mtp-backend-send-file` is called with integer parent ID and storage ID
- **THEN** both are converted to strings via `number-to-string` before passing to `call-process`

### Requirement: write-region saves buffer content to MTP device
`mtp-tramp-handle-write-region` SHALL accept START, END, FILENAME, APPEND, VISIT, LOCKNAME, and MUSTBENEW arguments. It SHALL write the region between START and END to a temporary local file, resolve the destination parent directory path to an object ID and storage ID from the cached path index, call `mtp-backend-send-file` with the temp file path, parent ID, and storage ID, then clean up the temp file.

#### Scenario: Successful write-region to device
- **WHEN** `(write-region start end "/mtp::/Document/new.txt")` is called and `/Document` exists in the cache with object ID 5 and storage ID 65537
- **THEN** the region is written to a temp file, `mtp-backend-send-file` is called with the temp path, parent ID 5, and storage ID 65537, and the temp file is deleted afterward

#### Scenario: Destination parent directory does not exist
- **WHEN** `write-region` is called with a destination whose parent directory is not in the cache
- **THEN** a `file-error` is signaled indicating the parent directory does not exist

#### Scenario: Write to root directory
- **WHEN** `write-region` is called with destination `/mtp::/newfile.txt` (parent is root `/`)
- **THEN** parent ID 0 and the device's storage ID from the connection property are used

### Requirement: Cache is invalidated and rebuilt after write
After a successful `mtp-backend-send-file` call, the handler SHALL flush Tramp file properties for the parent directory, re-run `mtp-backend-list-files`, rebuild the object tree and path index, and store the updated hash tables as connection properties.

#### Scenario: Cache rebuild after write-region
- **WHEN** `write-region` completes successfully to `/mtp::/Document/new.txt`
- **THEN** Tramp file properties for `/mtp::/Document/` are flushed, `mtp-backend-list-files` is called, and the object tree and path index connection properties are replaced with fresh data

#### Scenario: Cache rebuild after copy-file
- **WHEN** `copy-file` from a local file to an MTP path completes successfully
- **THEN** the same cache invalidation and rebuild sequence occurs

### Requirement: copy-file handles local-to-device direction
`mtp-tramp-handle-copy-file` SHALL detect when the source file is a local path (not a Tramp remote path) and the destination is an MTP path. In this case, it SHALL resolve the destination parent directory, call `mtp-backend-send-file` with the local source path, and invalidate the cache.

#### Scenario: Copy local file to device
- **WHEN** `(copy-file "/home/user/doc.pdf" "/mtp::/Document/doc.pdf")` is called
- **THEN** the handler calls `mtp-backend-send-file` with "/home/user/doc.pdf" as the local path, the parent ID of `/Document`, and its storage ID

#### Scenario: Destination already exists without ok-if-already-exists
- **WHEN** `copy-file` is called with a destination that already exists in the cache and OK-IF-ALREADY-EXISTS is nil
- **THEN** a `file-already-exists` error is signaled

#### Scenario: Destination already exists with ok-if-already-exists
- **WHEN** `copy-file` is called with a destination that already exists in the cache and OK-IF-ALREADY-EXISTS is non-nil
- **THEN** the upload proceeds and the existing file is overwritten (MTP creates a new object; the old one remains until cache rebuild reveals the new state)

### Requirement: write-region handles VISIT argument
After a successful upload, if VISIT is a string, `mtp-tramp-handle-write-region` SHALL call `tramp-set-file-property` to update file modification time. If VISIT is t or a string, the handler SHALL set `buffer-file-name` and clear the modified flag appropriately per Tramp conventions.

#### Scenario: VISIT is t
- **WHEN** `write-region` is called with VISIT as `t`
- **THEN** after successful upload, `set-visited-file-modtime` is called and `set-buffer-modified-p` is set to nil

#### Scenario: VISIT is nil
- **WHEN** `write-region` is called with VISIT as nil
- **THEN** the upload proceeds but no visit-related side effects occur
