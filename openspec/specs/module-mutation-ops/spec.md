## Purpose

Mutation operations for MTP devices via dynamic module interface: delete, mkdir, move, and rename objects.

## Requirements

### Requirement: mtp-module-delete deletes an object by ID
The function `mtp-module-delete` SHALL accept HANDLE and OBJECT-ID arguments. It SHALL call `LIBMTP_Delete_Object` to remove the object from the device. It SHALL return `t` on success. It SHALL signal `file-error` on failure, with the error message including the object ID and libmtp error details.

#### Scenario: Successful file deletion
- **WHEN** `mtp-module-delete` is called with a valid handle and an existing file's object ID
- **THEN** the function returns `t` and `mtp-module-list-dir` on the parent directory no longer includes an entry with that object's name

#### Scenario: Delete nonexistent object
- **WHEN** `mtp-module-delete` is called with a valid handle and an object ID that does not exist on the device
- **THEN** the function signals `file-error` with a message containing the object ID

#### Scenario: Delete with dead handle
- **WHEN** `mtp-module-delete` is called with a closed device handle
- **THEN** the function signals `file-error` with message "Device handle is not alive"

### Requirement: mtp-module-mkdir creates a directory and returns its ID
The function `mtp-module-mkdir` SHALL accept HANDLE, NAME (string), PARENT-ID (integer), and STORAGE-ID (integer) arguments. It SHALL call `LIBMTP_Create_Folder` to create the directory on the device. It SHALL return the new folder's object ID as an integer. It SHALL signal `file-error` if the returned ID is 0.

#### Scenario: Successful directory creation
- **WHEN** `mtp-module-mkdir` is called with a valid handle, a name string, a valid parent ID, and a valid storage ID
- **THEN** the function returns a positive integer (the new folder's object ID) and `mtp-module-list-dir` on the parent directory includes an entry with `:name` matching the given name and `:type` equal to `dir`

#### Scenario: Mkdir with dead handle
- **WHEN** `mtp-module-mkdir` is called with a closed device handle
- **THEN** the function signals `file-error` with message "Device handle is not alive"

### Requirement: mtp-module-move moves an object to a new parent
The function `mtp-module-move` SHALL accept HANDLE, OBJECT-ID (integer), STORAGE-ID (integer), and NEW-PARENT-ID (integer) arguments. It SHALL call `LIBMTP_Move_Object` to move the object. It SHALL return `t` on success. On failure, it SHALL signal `file-error` with a message containing "MoveObject" so callers can distinguish move-unsupported errors from general I/O errors.

#### Scenario: Successful move
- **WHEN** `mtp-module-move` is called with valid arguments on a device that supports MoveObject
- **THEN** the function returns `t` and `mtp-module-get-metadata` with the same object ID returns `:parent-id` equal to the new parent ID

#### Scenario: Move on device without MoveObject support
- **WHEN** `mtp-module-move` is called on a device that does not support MoveObject
- **THEN** the function signals `file-error` with a message containing "MoveObject"

#### Scenario: Move with dead handle
- **WHEN** `mtp-module-move` is called with a closed device handle
- **THEN** the function signals `file-error` with message "Device handle is not alive"

### Requirement: mtp-module-rename renames an object
The function `mtp-module-rename` SHALL accept HANDLE, OBJECT-ID (integer), NEW-NAME (string), and IS-DIR (boolean) arguments. When IS-DIR is non-nil, it SHALL call `LIBMTP_Set_Folder_Name`. When IS-DIR is nil, it SHALL call `LIBMTP_Set_File_Name`. It SHALL return `t` on success. It SHALL signal `file-error` on failure.

#### Scenario: Successful file rename
- **WHEN** `mtp-module-rename` is called with a valid handle, a file's object ID, a new name, and IS-DIR as nil
- **THEN** the function returns `t` and `mtp-module-get-metadata` with the same object ID returns `:name` equal to the new name

#### Scenario: Successful directory rename
- **WHEN** `mtp-module-rename` is called with a valid handle, a folder's object ID, a new name, and IS-DIR as non-nil
- **THEN** the function returns `t` and `mtp-module-get-metadata` with the same object ID returns `:name` equal to the new name

#### Scenario: Rename with dead handle
- **WHEN** `mtp-module-rename` is called with a closed device handle
- **THEN** the function signals `file-error` with message "Device handle is not alive"

### Requirement: Full lifecycle test validates create-verify-delete-verify
A full lifecycle test SHALL create a directory with `mtp-module-mkdir`, verify it appears in the parent listing via `mtp-module-list-dir`, delete it with `mtp-module-delete`, and verify it no longer appears in the parent listing.

#### Scenario: Mkdir then delete lifecycle
- **WHEN** a directory is created with `mtp-module-mkdir` and then deleted with `mtp-module-delete`
- **THEN** the directory appears in `mtp-module-list-dir` after creation and does not appear after deletion
