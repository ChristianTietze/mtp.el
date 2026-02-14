## Purpose

File transfer operations for MTP devices via dynamic module interface.

## Requirements

### Requirement: mtp-module-get-file downloads object to local path

The function `mtp-module-get-file` SHALL take three arguments: a `user-ptr` device handle, an integer object-id, and a string local-path. It SHALL validate the device handle via `validate_alive_handle` and signal `file-error` if the handle is dead. It SHALL call `LIBMTP_Get_File_To_File(dev, object_id, local_path, NULL, NULL)`. On success, it SHALL return the local-path string. On failure (non-zero return code), it SHALL extract the error stack via `LIBMTP_Get_Errorstack`, construct an error message that includes the object-id, signal `file-error`, and clear the error stack via `LIBMTP_Clear_Errorstack`.

#### Scenario: get-file downloads file and returns local path

- **WHEN** `(mtp-module-get-file handle object-id "/tmp/test-output.txt")` is called with a valid handle and a known object-id
- **THEN** the file exists at `/tmp/test-output.txt` and the function returns `"/tmp/test-output.txt"`

#### Scenario: get-file preserves file content integrity on round-trip

- **WHEN** a file is uploaded via `mtp-module-send-file`, then downloaded via `mtp-module-get-file` to a different local path
- **THEN** the SHA-256 hash of the downloaded file matches the SHA-256 hash of the original file

#### Scenario: get-file result has correct file size

- **WHEN** `(mtp-module-get-file handle object-id local-path)` completes successfully
- **THEN** the local file size (via `file-attribute-size`) matches the `:size` from `(mtp-module-get-metadata handle object-id)`

#### Scenario: get-file signals file-error with object-id for bogus object

- **WHEN** `(mtp-module-get-file handle 4294967295 "/tmp/bogus.txt")` is called with a nonexistent object-id
- **THEN** a `file-error` is signaled and the error message contains the string representation of the object-id

#### Scenario: get-file signals file-error on dead handle

- **WHEN** `(mtp-module-get-file handle object-id "/tmp/test.txt")` is called with a closed/dead device handle
- **THEN** a `file-error` is signaled with a message indicating the handle is not alive

### Requirement: mtp-module-send-file uploads local file and returns new object ID

The function `mtp-module-send-file` SHALL take five arguments: a `user-ptr` device handle, a string local-path, an integer parent-id, an integer storage-id, and a string filename. It SHALL validate the device handle via `validate_alive_handle` and signal `file-error` if the handle is dead. It SHALL call `stat(local_path)` to determine the file size; if `stat()` fails, it SHALL signal `file-error` before any MTP operation. It SHALL allocate a `LIBMTP_file_t` struct via `LIBMTP_new_file_t()`, set `filename` (from the FILENAME argument, not from `basename(local_path)`), `filesize` (from `stat`), `filetype` to `LIBMTP_FILETYPE_UNKNOWN`, `parent_id`, and `storage_id`. It SHALL call `LIBMTP_Send_File_From_File(dev, local_path, file_metadata, NULL, NULL)`. On success, it SHALL return the new object's `item_id` as an integer and free the metadata struct. On failure, it SHALL extract the error stack, construct an error message that includes the parent-id, signal `file-error`, free the metadata struct, and clear the error stack.

#### Scenario: send-file uploads and returns new object ID

- **WHEN** `(mtp-module-send-file handle "/tmp/test.txt" parent-id storage-id "test.txt")` is called with a valid local file
- **THEN** the function returns an integer (the new object's item_id) greater than 0

#### Scenario: send-file metadata matches after upload

- **WHEN** a file is uploaded via `mtp-module-send-file` and the returned object-id is queried via `mtp-module-get-metadata`
- **THEN** the metadata plist's `:name` matches the FILENAME argument and `:size` matches the local file's size

#### Scenario: send-file handles zero-byte file

- **WHEN** `(mtp-module-send-file handle "/tmp/empty.txt" parent-id storage-id "empty.txt")` is called with a zero-byte local file
- **THEN** the function returns an integer object-id, and downloading that object via `mtp-module-get-file` produces a zero-byte local file

#### Scenario: send-file signals file-error with parent-id for nonexistent parent

- **WHEN** `(mtp-module-send-file handle "/tmp/test.txt" 4294967295 storage-id "test.txt")` is called with a nonexistent parent-id
- **THEN** a `file-error` is signaled and the error message contains the string representation of the parent-id

#### Scenario: send-file signals file-error on dead handle

- **WHEN** `(mtp-module-send-file handle "/tmp/test.txt" parent-id storage-id "test.txt")` is called with a closed/dead device handle
- **THEN** a `file-error` is signaled with a message indicating the handle is not alive

#### Scenario: send-file signals file-error when local file does not exist

- **WHEN** `(mtp-module-send-file handle "/tmp/nonexistent-xyz.txt" parent-id storage-id "test.txt")` is called with a local path that does not exist
- **THEN** a `file-error` is signaled before any MTP operation

### Requirement: Error messages include identifying context

All `file-error` signals from `mtp-module-get-file` and `mtp-module-send-file` SHALL include identifying details in the error message. For `get-file`, the message SHALL contain the object-id that was involved. For `send-file`, the message SHALL contain the parent-id that was involved. When the libmtp error stack is available, the first error message from the stack SHALL be included.

#### Scenario: get-file error includes object-id

- **WHEN** `mtp-module-get-file` fails for object-id 12345
- **THEN** the `file-error` message contains "12345"

#### Scenario: send-file error includes parent-id

- **WHEN** `mtp-module-send-file` fails for parent-id 67890
- **THEN** the `file-error` message contains "67890"

### Requirement: LIBMTP_file_t struct is freed after send operation

The `LIBMTP_file_t` struct allocated by `LIBMTP_new_file_t()` SHALL be freed via `LIBMTP_destroy_file_t()` after `LIBMTP_Send_File_From_File` returns, regardless of success or failure. The filename string set on the struct SHALL be allocated via `strdup()` so that `LIBMTP_destroy_file_t` can safely free it.

#### Scenario: No memory leak on successful send

- **WHEN** `mtp-module-send-file` completes successfully
- **THEN** the `LIBMTP_file_t` struct is freed via `LIBMTP_destroy_file_t` (verified by code inspection)

#### Scenario: No memory leak on failed send

- **WHEN** `mtp-module-send-file` fails due to MTP error
- **THEN** the `LIBMTP_file_t` struct is still freed via `LIBMTP_destroy_file_t` (verified by code inspection)
