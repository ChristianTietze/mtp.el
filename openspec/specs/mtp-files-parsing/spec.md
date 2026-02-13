# mtp-files-parsing Specification

## Purpose
TBD - created by archiving change parse-mtp-files-output. Update Purpose after archive.
## Requirements
### Requirement: mtp-backend-list-files parses mtp-files output into object plists
`mtp-backend-list-files` SHALL accept a program name argument and call it via `call-process` with no additional arguments. It SHALL parse the stdout into a flat list of MTP object plists. Each plist SHALL contain the keys `:id` (integer), `:name` (string), `:size` (integer), `:type` (symbol `file` or `dir`), `:parent-id` (integer), `:storage-id` (integer), and `:mtime` (integer). The function SHALL signal `file-error` if the program exits with a non-zero status.

#### Scenario: Parse real Supernote mtp-files output
- **WHEN** `mtp-backend-list-files` is called with a program that produces the Supernote fixture output
- **THEN** it returns a list of object plists, the count matches the number of entries in the fixture, and each plist contains all seven required keys

#### Scenario: Non-zero exit code signals error
- **WHEN** the mtp-files program exits with a non-zero status code
- **THEN** `mtp-backend-list-files` signals a `file-error`

### Requirement: Empty device returns empty list
When `mtp-files` produces output with no file entries (only header/connection text), `mtp-backend-list-files` SHALL return an empty list (nil).

#### Scenario: No files on device
- **WHEN** `mtp-backend-list-files` is called and the program output contains no `File ID:` entries
- **THEN** the function returns nil

### Requirement: Directory entries have type dir
Objects whose `Filetype:` field value is `FOLDER` SHALL have `:type` set to the symbol `dir` in the resulting plist.

#### Scenario: Folder entry parsed as directory
- **WHEN** the mtp-files output contains an entry with `Filetype: FOLDER`
- **THEN** the corresponding object plist has `:type` equal to the symbol `dir`

### Requirement: File entries have type file
Objects whose `Filetype:` field value is anything other than `FOLDER` (e.g., `unknown`, `JPEG`, `PNG`) SHALL have `:type` set to the symbol `file`.

#### Scenario: Non-folder entry parsed as file
- **WHEN** the mtp-files output contains an entry with `Filetype: unknown`
- **THEN** the corresponding object plist has `:type` equal to the symbol `file`

### Requirement: Files with spaces in names are parsed correctly
`mtp-backend-list-files` SHALL correctly parse filenames that contain spaces, preserving the full filename string from the `Filename:` field.

#### Scenario: Filename with spaces
- **WHEN** the mtp-files output contains an entry with `Filename: My Document File.pdf`
- **THEN** the corresponding object plist has `:name` equal to `"My Document File.pdf"`

### Requirement: Zero-byte files are parsed correctly
`mtp-backend-list-files` SHALL correctly parse entries where `File size` is 0, setting `:size` to the integer 0.

#### Scenario: Zero-byte file
- **WHEN** the mtp-files output contains an entry with `File size 0 (0 KB) bytes`
- **THEN** the corresponding object plist has `:size` equal to 0

### Requirement: Absent modification date uses zero placeholder
When the `mtp-files` output does not include a modification date field for an entry, the object plist SHALL have `:mtime` set to the integer 0.

#### Scenario: No mtime in output
- **WHEN** the mtp-files output contains entries without a modification date field
- **THEN** each corresponding object plist has `:mtime` equal to 0

### Requirement: Storage ID parsed as integer from hex
The `Storage ID:` field value (formatted as `0xNNNNNNNN`) SHALL be parsed as a hexadecimal integer and stored as `:storage-id`.

#### Scenario: Hex storage ID conversion
- **WHEN** the mtp-files output contains `Storage ID: 0x00010001`
- **THEN** the corresponding object plist has `:storage-id` equal to 65537

### Requirement: Malformed entries are skipped
If an entry block is missing required fields (`File ID:` or `Filename:`), `mtp-backend-list-files` SHALL skip that entry and continue parsing remaining entries. It SHALL NOT signal an error for individual malformed entries.

#### Scenario: Entry missing File ID is skipped
- **WHEN** the mtp-files output contains a block with `Filename:` but no `File ID:`
- **THEN** that entry is not included in the returned list, and other valid entries are still returned

