## ADDED Requirements

### Requirement: Backend downloads file by object ID
`mtp-backend-get-file` SHALL accept a program path, an integer object ID, and a local destination path. It SHALL invoke the program via `call-process` with the object ID and local path as positional arguments. On zero exit status, it SHALL return the local path. On non-zero exit status, it SHALL signal `file-error` with the stderr output included in the error message.

#### Scenario: Successful file download
- **WHEN** `mtp-backend-get-file` is called with a valid program, object ID 42, and local path "/tmp/mtp-download"
- **THEN** the program is invoked as `(call-process program nil (buffer stderr-file) nil "42" "/tmp/mtp-download")` and the function returns "/tmp/mtp-download"

#### Scenario: CLI tool exits with error
- **WHEN** `mtp-backend-get-file` is called and the program exits with non-zero status
- **THEN** a `file-error` is signaled containing the stderr output from the program

#### Scenario: Object ID is passed as string
- **WHEN** `mtp-backend-get-file` is called with an integer object ID
- **THEN** the object ID is converted to a string before passing to `call-process`

### Requirement: Tramp handler downloads file to temp path
`mtp-tramp-handle-file-local-copy` SHALL accept a Tramp MTP filename, open the connection via `mtp-tramp-maybe-open-connection`, resolve the local path component to an object ID via the cached path index, create a temp file via `tramp-make-tramp-temp-file`, download the file via `mtp-backend-get-file`, and return the local temp file path.

#### Scenario: Successful file-local-copy
- **WHEN** `file-local-copy` is called on "/mtp::/Document/test.pdf" and the path exists in the cache
- **THEN** the handler creates a temp file, downloads the MTP object to it, and returns the temp file path

#### Scenario: Nonexistent path signals error
- **WHEN** `file-local-copy` is called on "/mtp::/nonexistent/file.txt" and the path does not exist in the cache
- **THEN** a `file-missing` error is signaled indicating the file was not found

#### Scenario: Progress reporting via tramp-message
- **WHEN** `mtp-tramp-handle-file-local-copy` downloads a file
- **THEN** it reports progress via `tramp-message` before initiating the download

### Requirement: find-file works on MTP paths
Calling `find-file` on an MTP path SHALL download the file to a local temp copy and open it in a buffer, since `tramp-handle-insert-file-contents` delegates to `file-local-copy`.

#### Scenario: Opening a device file in Emacs
- **WHEN** `(find-file "/mtp::/Document/test.pdf")` is evaluated with a mocked backend
- **THEN** the file is downloaded to a temp location and opened in a buffer
