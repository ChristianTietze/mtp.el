## MODIFIED Requirements

### Requirement: Backend delete file
The system SHALL provide `mtp-backend-delete-file` that calls the `mtp-delfile` CLI tool with the `-n` flag followed by the object ID. It SHALL return `t` on success and signal `file-error` with stderr contents on non-zero exit.

#### Scenario: Successful single file deletion
- **WHEN** `mtp-backend-delete-file` is called with a valid program path and object ID
- **THEN** it calls `mtp-delfile` with `-n` flag followed by the object ID as a string argument and returns `t`

#### Scenario: CLI tool exits with error
- **WHEN** `mtp-backend-delete-file` is called and the CLI tool exits with non-zero status
- **THEN** it signals `file-error` including the program name, exit code, and stderr contents

#### Scenario: Stderr temp file cleanup
- **WHEN** `mtp-backend-delete-file` completes (success or error)
- **THEN** the temporary stderr file is deleted
