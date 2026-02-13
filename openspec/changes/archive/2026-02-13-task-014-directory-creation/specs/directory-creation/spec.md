## ADDED Requirements

### Requirement: Backend make directory
The system SHALL provide `mtp-backend-make-directory` that calls the `mtp-newfolder` CLI tool with a folder name, parent object ID, and storage ID. It SHALL return `t` on success and signal `file-error` with stderr contents on non-zero exit.

#### Scenario: Successful directory creation
- **WHEN** `mtp-backend-make-directory` is called with a valid program path, folder name, parent ID, and storage ID
- **THEN** it calls `mtp-newfolder` with the name, parent-id as string, and storage-id as string, and returns `t`

#### Scenario: CLI tool exits with error
- **WHEN** `mtp-backend-make-directory` is called and the CLI tool exits with non-zero status
- **THEN** it signals `file-error` including the program name, exit code, and stderr contents

#### Scenario: Stderr temp file cleanup
- **WHEN** `mtp-backend-make-directory` completes (success or error)
- **THEN** the temporary stderr file is deleted

### Requirement: Tramp make-directory handler
The system SHALL provide `mtp-tramp-handle-make-directory` that resolves a Tramp MTP directory path, creates it on the device via the backend, and rebuilds the cache.

#### Scenario: Create a directory at the root level
- **WHEN** `mtp-tramp-handle-make-directory` is called with a path like `/mtp::/NewFolder`
- **THEN** it calls `mtp-backend-make-directory` with the `mtp-newfolder-program`, the directory name "NewFolder", parent-id 0, and the device storage-id, then calls `mtp-tramp--refresh-cache`

#### Scenario: Create a directory inside an existing subdirectory
- **WHEN** `mtp-tramp-handle-make-directory` is called with a path like `/mtp::/Document/SubDir`
- **THEN** it resolves "/Document" to its object ID and storage ID from the path-index and object-tree, calls `mtp-backend-make-directory` with the resolved parent-id and storage-id, then calls `mtp-tramp--refresh-cache`

#### Scenario: Parent directory does not exist without PARENTS flag
- **WHEN** `mtp-tramp-handle-make-directory` is called with a path whose parent does not exist in the path-index and PARENTS is nil
- **THEN** it signals `file-error` indicating the parent directory does not exist

#### Scenario: Directory name already exists
- **WHEN** `mtp-tramp-handle-make-directory` is called with a path that already exists in the path-index and PARENTS is nil
- **THEN** it signals `file-already-exists`

### Requirement: PARENTS flag creates intermediate directories
The system SHALL support the PARENTS flag on `mtp-tramp-handle-make-directory`. When PARENTS is non-nil, the handler SHALL walk path components from the root, creating each missing intermediate directory via the backend and refreshing the cache after each creation.

#### Scenario: Create nested directories with PARENTS
- **WHEN** `mtp-tramp-handle-make-directory` is called with a path like `/mtp::/A/B/C` where none of A, B, or C exist, and PARENTS is non-nil
- **THEN** it creates directory "A" at root, refreshes cache, creates "B" under "A", refreshes cache, creates "C" under "B", refreshes cache

#### Scenario: PARENTS with some components already existing
- **WHEN** `mtp-tramp-handle-make-directory` is called with PARENTS non-nil and some path components already exist as directories
- **THEN** existing directory components are skipped and only missing components are created

#### Scenario: PARENTS when target already exists as directory
- **WHEN** `mtp-tramp-handle-make-directory` is called with PARENTS non-nil and the full target path already exists as a directory
- **THEN** it succeeds silently without error (matching `mkdir -p` behavior)

#### Scenario: PARENTS when path component exists as file
- **WHEN** `mtp-tramp-handle-make-directory` is called with PARENTS non-nil and an intermediate path component exists as a file (not directory)
- **THEN** it signals `file-error` indicating the path component is not a directory

### Requirement: Cache invalidation after directory creation
The system SHALL rebuild the full object cache after each successful directory creation by calling `mtp-tramp--refresh-cache`.

#### Scenario: Cache rebuilt after single directory creation
- **WHEN** a directory is successfully created via `mtp-tramp-handle-make-directory` without PARENTS
- **THEN** `mtp-tramp--refresh-cache` is called exactly once, re-fetching the file listing and rebuilding object-tree, path-index, and root-objects

#### Scenario: Cache rebuilt after each intermediate directory in PARENTS mode
- **WHEN** multiple intermediate directories are created via PARENTS mode
- **THEN** `mtp-tramp--refresh-cache` is called after each individual `mtp-backend-make-directory` call so that subsequent creations can resolve the newly created parent's object ID
