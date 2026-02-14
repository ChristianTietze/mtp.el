# tramp-module-dispatch

## Purpose

Handler dispatch in mtp-tramp.el for module backend operations. When `mtp-backend-type` is `module` (using dynamic module API), Tramp handlers use module-specific dispatch paths with device handles and storage-ids instead of cached object trees.

## Requirements

### Requirement: Connection open stores module backend properties

`mtp-tramp-maybe-open-connection` SHALL, when `mtp-backend-type` is `module`, perform the following sequence: detect devices, match host, call `mtp-backend-open` with the device's bus and devnum, call `mtp-module-storage-info` to obtain the primary storage-id, and store `mtp-device-handle`, `mtp-storage-id`, and `mtp-backend-type` = `module` as Tramp connection properties. It SHALL NOT build an object tree or path index. It SHALL log "MTP [module]: opened device NAME (bus=B dev=D) handle=<user-ptr>" at tramp-message level 3.

#### Scenario: Module connection open with single device
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-maybe-open-connection` is called and one device is connected
- **THEN** connection properties `mtp-device-handle`, `mtp-storage-id`, and `mtp-backend-type` are set, no `mtp-object-tree` or `mtp-path-index` properties exist, and the open log message is emitted

#### Scenario: Module connection open with named device
- **WHEN** `mtp-backend-type` is `module` and vec host matches a known device name
- **THEN** the matching device is opened via `mtp-backend-open` and connection properties are stored

### Requirement: CLI connection open is unchanged

`mtp-tramp-maybe-open-connection` SHALL, when `mtp-backend-type` is `cli`, execute the existing code path unchanged: detect devices, match host, build full object tree and path index, store them as connection properties. It SHALL store `mtp-backend-type` = `cli` as a connection property.

#### Scenario: CLI connection open
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-maybe-open-connection` is called
- **THEN** connection properties include `mtp-object-tree`, `mtp-path-index`, `mtp-root-objects`, and `mtp-backend-type` = `cli`

### Requirement: file-attributes resolves via module backend

`mtp-tramp-handle-file-attributes` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to resolve the path to an object-id, then use `mtp-backend-list-dir` on the parent directory to find the object's metadata, and return an 11-element file attributes list. For root path "/", it SHALL return synthetic directory attributes without device queries.

#### Scenario: Module file-attributes for existing file
- **WHEN** backend type is `module` and `file-attributes` is called for an existing file path
- **THEN** the function returns an 11-element list with correct type (nil for file), size, and mode string

#### Scenario: Module file-attributes for nonexistent path
- **WHEN** backend type is `module` and `file-attributes` is called for a path that does not exist
- **THEN** the function returns nil

#### Scenario: Module file-attributes for root
- **WHEN** backend type is `module` and `file-attributes` is called for "/"
- **THEN** the function returns a directory attributes list without querying the device

### Requirement: file-exists-p resolves via module backend

`mtp-tramp-handle-file-exists-p` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to check path existence. It SHALL return t if the path resolves to an object-id, nil otherwise. Root path "/" SHALL always return t.

#### Scenario: Module file-exists-p for existing file
- **WHEN** backend type is `module` and `file-exists-p` is called for a path that exists on device
- **THEN** the function returns t

#### Scenario: Module file-exists-p for nonexistent path
- **WHEN** backend type is `module` and `file-exists-p` is called for a path that does not exist
- **THEN** the function returns nil

### Requirement: directory-files-and-attributes uses module list-dir

`mtp-tramp-handle-directory-files-and-attributes` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to get the directory's object-id (0 for root), then `mtp-backend-list-dir` to enumerate children. It SHALL include "." and ".." entries. It SHALL respect the `match`, `nosort`, and `count` parameters.

#### Scenario: Module directory listing at root
- **WHEN** backend type is `module` and `directory-files-and-attributes` is called for "/"
- **THEN** the function returns entries from `mtp-backend-list-dir` with "." and ".." entries included

#### Scenario: Module directory listing with match filter
- **WHEN** backend type is `module` and `directory-files-and-attributes` is called with a match regexp
- **THEN** only entries whose names match the regexp are included (plus "." and "..")

### Requirement: file-name-all-completions uses module list-dir

`mtp-tramp-handle-file-name-all-completions` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` and `mtp-backend-list-dir` to enumerate children. Directory entries SHALL have trailing "/" appended.

#### Scenario: Module completions for directory
- **WHEN** backend type is `module` and `file-name-all-completions` is called with a prefix
- **THEN** matching child names are returned with "/" suffix for directories

### Requirement: file-local-copy uses module get-file

`mtp-tramp-handle-file-local-copy` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to get the object-id, then `mtp-backend-get-file` (passing vec) to download to a temp file. It SHALL signal `file-missing` if the path does not exist.

#### Scenario: Module file-local-copy for existing file
- **WHEN** backend type is `module` and `file-local-copy` is called for an existing file
- **THEN** the file is downloaded to a temp path and the temp path is returned

#### Scenario: Module file-local-copy for nonexistent file
- **WHEN** backend type is `module` and `file-local-copy` is called for a path that does not exist
- **THEN** a `file-missing` error is signaled

### Requirement: write-region uses module send-file

`mtp-tramp-handle-write-region` SHALL, when backend type is `module`, resolve the parent directory via `mtp-backend-resolve-path`, delete any existing file at the destination via `mtp-backend-delete-file`, write buffer contents to a temp file, then upload via `mtp-backend-send-file` (passing vec). It SHALL flush Tramp file properties after upload.

#### Scenario: Module write-region to new file
- **WHEN** backend type is `module` and `write-region` is called for a path that does not exist
- **THEN** the buffer contents are uploaded to the device via `mtp-backend-send-file`

#### Scenario: Module write-region to existing file
- **WHEN** backend type is `module` and `write-region` is called for a path that already exists
- **THEN** the existing file is deleted first, then the new content is uploaded

### Requirement: copy-file uses module backend

`mtp-tramp-handle-copy-file` SHALL, when backend type is `module`, use dispatch functions (`mtp-backend-get-file`, `mtp-backend-send-file`, `mtp-backend-delete-file`) with vec for all copy directions (device-to-local, local-to-device, device-to-device).

#### Scenario: Module copy device-to-local
- **WHEN** backend type is `module` and `copy-file` is called from device to local
- **THEN** `mtp-backend-get-file` is called with vec and the file is downloaded

#### Scenario: Module copy local-to-device
- **WHEN** backend type is `module` and `copy-file` is called from local to device
- **THEN** `mtp-backend-send-file` is called with vec and the file is uploaded

### Requirement: delete-file uses module backend

`mtp-tramp-handle-delete-file` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to get the object-id, then `mtp-backend-delete-file` (passing vec) to delete. It SHALL flush Tramp file properties after deletion.

#### Scenario: Module delete-file for existing file
- **WHEN** backend type is `module` and `delete-file` is called for an existing file
- **THEN** the file is deleted via `mtp-backend-delete-file` and file properties are flushed

### Requirement: delete-directory uses module backend with recursive list-dir

`mtp-tramp-handle-delete-directory` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to get the directory's object-id, then if recursive, use `mtp-backend-list-dir` recursively to collect all descendant object-ids depth-first, delete them in reverse order, and finally delete the directory itself.

#### Scenario: Module recursive delete-directory
- **WHEN** backend type is `module` and `delete-directory` is called with recursive=t
- **THEN** all descendants are collected via recursive `mtp-backend-list-dir` calls, deleted depth-first, then the directory itself is deleted

#### Scenario: Module delete-directory non-empty without recursive
- **WHEN** backend type is `module` and `delete-directory` is called without recursive on a non-empty directory
- **THEN** a `file-error` is signaled

### Requirement: make-directory uses module backend

`mtp-tramp-handle-make-directory` SHALL, when backend type is `module`, use `mtp-backend-resolve-path` to resolve parent directories, then `mtp-backend-make-directory` (passing vec) to create the directory. With `parents` non-nil, it SHALL create intermediate directories.

#### Scenario: Module make-directory at root
- **WHEN** backend type is `module` and `make-directory` is called for a direct child of root
- **THEN** `mtp-backend-make-directory` is called with parent-id 0 and the device's storage-id

### Requirement: rename-file uses module backend

`mtp-tramp-handle-rename-file` SHALL, when backend type is `module`, use `mtp-backend-rename-file` (passing vec and source-parent-id) for same-device renames. Cross-device renames SHALL use copy+delete as in the CLI path.

#### Scenario: Module rename-file same device
- **WHEN** backend type is `module` and `rename-file` is called between two paths on the same device
- **THEN** `mtp-backend-rename-file` is called with vec and source-parent-id

### Requirement: file-system-info returns live data for module

`mtp-tramp-handle-file-system-info` SHALL, when backend type is `module`, call `mtp-module-storage-info` with the device handle to get live storage capacity and free space. It SHALL return (TOTAL FREE FREE) as a 3-element list.

#### Scenario: Module file-system-info live query
- **WHEN** backend type is `module` and `file-system-info` is called
- **THEN** `mtp-module-storage-info` is called and the returned capacity and free-space are used

### Requirement: mtp-disconnect closes module handle

`mtp-disconnect` SHALL, when the connection's `mtp-backend-type` is `module`, call `mtp-backend-close` with the stored device handle before flushing connection properties. It SHALL log "MTP [module]: released device handle" at tramp-message level 3.

#### Scenario: Module disconnect releases handle
- **WHEN** `mtp-disconnect` is called on a module-connected device
- **THEN** `mtp-backend-close` is called with the device handle and the log message is emitted

#### Scenario: CLI disconnect unchanged
- **WHEN** `mtp-disconnect` is called on a CLI-connected device
- **THEN** `mtp-backend-close` is NOT called and existing behavior is preserved

### Requirement: Module refresh-cache flushes file properties only

`mtp-tramp--refresh-cache` SHALL, when backend type is `module`, flush Tramp file properties via `tramp-flush-directory-properties` without rebuilding object tree or path index.

#### Scenario: Module refresh-cache
- **WHEN** backend type is `module` and `mtp-tramp--refresh-cache` is called
- **THEN** only `tramp-flush-directory-properties` is called, no object tree is rebuilt
