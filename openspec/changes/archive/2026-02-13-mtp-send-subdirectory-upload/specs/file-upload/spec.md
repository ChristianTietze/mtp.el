## MODIFIED Requirements

### Requirement: Backend uploads file by parent ID and storage ID
`mtp-backend-send-file` SHALL accept a program path, a local file path, an integer parent ID, and an integer storage ID. It SHALL invoke the program via `call-process` with the local path, parent ID (as string), and storage ID (as string) as positional arguments. The program MUST support uploading to non-root directories by using the provided parent ID (not hardcoding parent_id=0). On zero exit status, it SHALL return `t`. On non-zero exit status, it SHALL signal `file-error` with the stderr output included in the error message.

#### Scenario: Successful file upload
- **WHEN** `mtp-backend-send-file` is called with a valid program, local path "/tmp/new.txt", parent ID 5, and storage ID 65537
- **THEN** the program is invoked as `(call-process program nil (buffer stderr-file) nil "/tmp/new.txt" "5" "65537")` and the function returns `t`

#### Scenario: CLI tool exits with error
- **WHEN** `mtp-backend-send-file` is called and the program exits with non-zero status
- **THEN** a `file-error` is signaled containing the stderr output from the program

#### Scenario: Integer arguments are converted to strings
- **WHEN** `mtp-backend-send-file` is called with integer parent ID and storage ID
- **THEN** both are converted to strings via `number-to-string` before passing to `call-process`

#### Scenario: Upload to subdirectory succeeds
- **WHEN** `mtp-backend-send-file` is called with parent ID 42 (representing `/Document/Archive/` directory)
- **THEN** the program uses parent ID 42 (not hardcoded 0), and the file appears in `/Document/Archive/` after cache rebuild

## ADDED Requirements

### Requirement: C helper tool supports parent ID and storage ID
The `mtp-send` C program SHALL accept three positional arguments: `<local-file>` (path to local file), `<parent-id>` (integer object ID of parent directory), and `<storage-id>` (integer storage ID). It SHALL open the first available MTP device, create a file metadata object with the basename of local-file as filename, the provided parent_id, storage_id, and the file's size, then send the file using `LIBMTP_Send_File_From_File()`. On success, it SHALL exit with status 0. On any error (device open failure, file read error, send failure), it SHALL write an error message to stderr and exit with non-zero status.

#### Scenario: Successful upload to subdirectory
- **WHEN** `mtp-send /tmp/doc.txt 42 65537` is invoked and object ID 42 is a directory on storage 65537
- **THEN** the program creates a file object with parent_id=42, storage_id=65537, filename="doc.txt", size=<file size>, sends the file, and exits 0

#### Scenario: MTP device not found
- **WHEN** `mtp-send` is invoked with no MTP device connected
- **THEN** the program writes "Error: No MTP devices found" to stderr and exits with non-zero status

#### Scenario: File read error
- **WHEN** `mtp-send /nonexistent.txt 0 65537` is invoked
- **THEN** the program writes an error message to stderr and exits with non-zero status

#### Scenario: Parent ID does not exist on device
- **WHEN** `mtp-send /tmp/doc.txt 99999 65537` is invoked with an invalid parent_id
- **THEN** the `LIBMTP_Send_File_From_File()` call fails, the program writes an error to stderr, and exits non-zero

### Requirement: mtp-sendfile-program default uses mtp-send
The `mtp-sendfile-program` defcustom SHALL have a default value of `"mtp-send"` (not `"mtp-sendfile"`). Users MAY customize this to point to an alternative program that accepts the same argument signature.

#### Scenario: Default configuration uses mtp-send
- **WHEN** a user installs mtp.el without customization
- **THEN** `mtp-sendfile-program` evaluates to `"mtp-send"`

#### Scenario: User overrides with custom program
- **WHEN** a user sets `(setq mtp-sendfile-program "/usr/local/bin/my-mtp-send")`
- **THEN** `mtp-backend-send-file` calls the custom program with the standard argument signature

### Requirement: Makefile compiles C helper tool
The Makefile SHALL provide a `tools` target that compiles `tools/mtp-send.c` to `tools/mtp-send` using `pkg-config --cflags --libs libmtp` for compiler and linker flags. On compilation failure, the target SHALL exit with a non-zero status and display the compiler error.

#### Scenario: Successful compilation
- **WHEN** `make tools` is invoked with libmtp dev headers installed
- **THEN** `tools/mtp-send.c` is compiled to `tools/mtp-send` with no errors

#### Scenario: libmtp not installed
- **WHEN** `make tools` is invoked without libmtp dev headers
- **THEN** `pkg-config` fails, the compiler reports missing headers, and `make` exits non-zero with a clear error message
