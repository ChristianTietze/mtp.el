# file-deletion Specification

## Purpose
TBD - created by archiving change task-013-file-deletion. Update Purpose after archive.
## Requirements
### Requirement: Backend delete file
The system SHALL provide `mtp-backend-delete-file` that calls the `mtp-delfile` CLI tool with a given object ID. It SHALL return `t` on success and signal `file-error` with stderr contents on non-zero exit.

#### Scenario: Successful single file deletion
- **WHEN** `mtp-backend-delete-file` is called with a valid program path and object ID
- **THEN** it calls `mtp-delfile` with the object ID as a string argument and returns `t`

#### Scenario: CLI tool exits with error
- **WHEN** `mtp-backend-delete-file` is called and the CLI tool exits with non-zero status
- **THEN** it signals `file-error` including the program name, exit code, and stderr contents

#### Scenario: Stderr temp file cleanup
- **WHEN** `mtp-backend-delete-file` completes (success or error)
- **THEN** the temporary stderr file is deleted

### Requirement: Tramp delete-file handler
The system SHALL provide `mtp-tramp-handle-delete-file` that resolves a Tramp MTP file path to an object ID, deletes it via the backend, and rebuilds the cache.

#### Scenario: Delete an existing file
- **WHEN** `mtp-tramp-handle-delete-file` is called with a valid MTP file path
- **THEN** it resolves the path to an object ID via the path-index, calls `mtp-backend-delete-file` with the `mtp-delfile-program` and object ID, and calls `mtp-tramp--refresh-cache` to rebuild the cache

#### Scenario: Delete a nonexistent file
- **WHEN** `mtp-tramp-handle-delete-file` is called with a path that does not exist in the path-index
- **THEN** it signals `file-error` indicating the file was not found

#### Scenario: Trash parameter is ignored
- **WHEN** `mtp-tramp-handle-delete-file` is called with a non-nil TRASH argument
- **THEN** the TRASH argument is accepted but ignored; the file is permanently deleted

### Requirement: Tramp delete-directory handler
The system SHALL provide `mtp-tramp-handle-delete-directory` that deletes an MTP directory. With the RECURSIVE flag, it SHALL collect all descendant objects depth-first and delete each one before deleting the directory itself.

#### Scenario: Delete an empty directory
- **WHEN** `mtp-tramp-handle-delete-directory` is called on an existing empty directory without the RECURSIVE flag
- **THEN** it deletes the directory object via the backend and rebuilds the cache

#### Scenario: Delete a non-empty directory without recursive flag
- **WHEN** `mtp-tramp-handle-delete-directory` is called on a non-empty directory without the RECURSIVE flag
- **THEN** it signals `file-error` with "Directory not empty"

#### Scenario: Recursive directory deletion
- **WHEN** `mtp-tramp-handle-delete-directory` is called on a directory containing files and subdirectories with RECURSIVE non-nil
- **THEN** it collects all descendant objects depth-first from the object tree, deletes each descendant via `mtp-backend-delete-file` (deepest first), then deletes the directory itself, and rebuilds the cache once after all deletions

#### Scenario: Delete a nonexistent directory
- **WHEN** `mtp-tramp-handle-delete-directory` is called with a path that does not exist in the path-index
- **THEN** it signals `file-error` indicating the directory was not found

#### Scenario: Trash parameter is ignored for directories
- **WHEN** `mtp-tramp-handle-delete-directory` is called with a non-nil TRASH argument
- **THEN** the TRASH argument is accepted but ignored; the directory is permanently deleted

### Requirement: Cache invalidation after deletion
The system SHALL rebuild the full object cache after any successful deletion operation by calling `mtp-tramp--refresh-cache`.

#### Scenario: Cache rebuilt after single file delete
- **WHEN** a file is successfully deleted via `mtp-tramp-handle-delete-file`
- **THEN** `mtp-tramp--refresh-cache` is called exactly once, re-fetching the file listing and rebuilding object-tree, path-index, and root-objects

#### Scenario: Cache rebuilt once after recursive directory delete
- **WHEN** a directory with descendants is recursively deleted via `mtp-tramp-handle-delete-directory`
- **THEN** `mtp-tramp--refresh-cache` is called exactly once after all individual deletions complete

