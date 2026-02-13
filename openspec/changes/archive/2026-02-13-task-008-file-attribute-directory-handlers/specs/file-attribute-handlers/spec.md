## ADDED Requirements

### Requirement: file-attributes returns 11-element list for files
`mtp-tramp-handle-file-attributes` SHALL call `mtp-tramp-maybe-open-connection`, look up the localname in the path-index connection property, and return an 11-element list in the format `(nil 1 "mtp" "mtp" MTIME MTIME MTIME SIZE "-rw-r--r--" OBJ-ID 0)` for regular files. MTIME SHALL be the object's `:mtime` value encoded as an Emacs time value, or `tramp-time-dont-know` when `:mtime` is 0. SIZE SHALL be the object's `:size`. OBJ-ID SHALL be the object's `:id`.

#### Scenario: Attributes of a regular file
- **WHEN** `file-attributes` is called on `/mtp::/Document/file.pdf` and the path-index contains `/Document/file.pdf` mapped to an object with `:type` `file`, `:size` 524288, `:mtime` 0, `:id` 100
- **THEN** it returns `(nil 1 "mtp" "mtp" MTIME MTIME MTIME 524288 "-rw-r--r--" 100 0)` where MTIME is `tramp-time-dont-know`

#### Scenario: Attributes of a file with nonzero mtime
- **WHEN** `file-attributes` is called on a path mapped to an object with `:mtime` 1700000000
- **THEN** the three time fields in the returned list encode the value 1700000000 as an Emacs time value

### Requirement: file-attributes returns 11-element list for directories
`mtp-tramp-handle-file-attributes` SHALL return `(t 1 "mtp" "mtp" MTIME MTIME MTIME 0 "drwxr-xr-x" OBJ-ID 0)` for directory objects.

#### Scenario: Attributes of a directory
- **WHEN** `file-attributes` is called on `/mtp::/Document/` and the path-index contains `/Document` mapped to an object with `:type` `dir`, `:id` 1
- **THEN** it returns `(t 1 "mtp" "mtp" MTIME MTIME MTIME 0 "drwxr-xr-x" 1 0)`

### Requirement: file-attributes returns synthetic entry for root
`mtp-tramp-handle-file-attributes` SHALL return a synthetic directory entry for the root path "/" with inode 0 and mtime `tramp-time-dont-know`.

#### Scenario: Attributes of root path
- **WHEN** `file-attributes` is called on `/mtp::/`
- **THEN** it returns `(t 1 "mtp" "mtp" MTIME MTIME MTIME 0 "drwxr-xr-x" 0 0)` where MTIME is `tramp-time-dont-know`

### Requirement: file-attributes returns nil for nonexistent path
`mtp-tramp-handle-file-attributes` SHALL return nil when the localname does not exist in the path-index and is not the root path.

#### Scenario: Attributes of nonexistent path
- **WHEN** `file-attributes` is called on `/mtp::/NoSuchFile.txt` and the path is not in the path-index
- **THEN** it returns nil

### Requirement: file-exists-p returns t for existing paths
`mtp-tramp-handle-file-exists-p` SHALL call `mtp-tramp-maybe-open-connection` and return t if the localname exists in the path-index or is the root path "/".

#### Scenario: Existing file
- **WHEN** `file-exists-p` is called on `/mtp::/Document/file.pdf` and the path-index contains `/Document/file.pdf`
- **THEN** it returns t

#### Scenario: Existing directory
- **WHEN** `file-exists-p` is called on `/mtp::/Document/` and the path-index contains `/Document`
- **THEN** it returns t

#### Scenario: Root path
- **WHEN** `file-exists-p` is called on `/mtp::/`
- **THEN** it returns t

### Requirement: file-exists-p returns nil for nonexistent paths
`mtp-tramp-handle-file-exists-p` SHALL return nil when the localname does not exist in the path-index and is not the root path.

#### Scenario: Nonexistent path
- **WHEN** `file-exists-p` is called on `/mtp::/NoSuchFile.txt` and the path is not in the path-index
- **THEN** it returns nil

### Requirement: directory-files-and-attributes returns entries with dot directories
`mtp-tramp-handle-directory-files-and-attributes` SHALL call `mtp-tramp-maybe-open-connection`, retrieve children of the directory via `mtp-tramp-children`, and return a list of `(NAME . ATTRS)` cons cells. The list SHALL include "." and ".." entries. "." SHALL have the directory's own attributes. ".." SHALL have the parent directory's attributes, or the same as "." for the root directory.

#### Scenario: Root directory listing includes dot entries
- **WHEN** `directory-files-and-attributes` is called on `/mtp::/` and the root has children Document, Note, EXPORT
- **THEN** the result includes entries for ".", "..", "Document", "Note", and "EXPORT"

#### Scenario: Subdirectory listing includes dot entries
- **WHEN** `directory-files-and-attributes` is called on `/mtp::/Document/` and Document contains file.pdf
- **THEN** the result includes entries for ".", "..", and "file.pdf"

### Requirement: directory-files-and-attributes respects MATCH regexp
When MATCH is non-nil, `mtp-tramp-handle-directory-files-and-attributes` SHALL filter entries to only include those whose names match the MATCH regexp. "." and ".." SHALL be included only if they match.

#### Scenario: MATCH filters entries
- **WHEN** `directory-files-and-attributes` is called with MATCH `"\\.pdf$"` on a directory containing "file.pdf", "note.txt", ".", ".."
- **THEN** the result includes only "file.pdf"

### Requirement: directory-files-and-attributes respects NOSORT
When NOSORT is nil, `mtp-tramp-handle-directory-files-and-attributes` SHALL sort entries alphabetically by name. When NOSORT is non-nil, entries MAY be returned in any order.

#### Scenario: Sorted by default
- **WHEN** `directory-files-and-attributes` is called with NOSORT nil on a directory containing "Zebra.txt" and "Alpha.txt"
- **THEN** the entries are returned in order: ".", "..", "Alpha.txt", "Zebra.txt"

#### Scenario: Unsorted when NOSORT is t
- **WHEN** `directory-files-and-attributes` is called with NOSORT t
- **THEN** the result contains all expected entries (order is unspecified)

### Requirement: directory-files-and-attributes supports FULL parameter
When FULL is non-nil, `mtp-tramp-handle-directory-files-and-attributes` SHALL return entry names as full Tramp file names (e.g., `/mtp::/Document/file.pdf` instead of `file.pdf`).

#### Scenario: FULL returns absolute Tramp paths
- **WHEN** `directory-files-and-attributes` is called with FULL t on `/mtp::/Document/`
- **THEN** entry names are full paths like `/mtp::/Document/file.pdf`

### Requirement: directory-files-and-attributes supports COUNT parameter
When COUNT is non-nil, `mtp-tramp-handle-directory-files-and-attributes` SHALL return at most COUNT entries.

#### Scenario: COUNT limits results
- **WHEN** `directory-files-and-attributes` is called with COUNT 2 on a directory with 5 children
- **THEN** the result contains exactly 2 entries

### Requirement: file-readable-p delegates to file-exists-p
`mtp-tramp-handle-file-readable-p` SHALL return the same result as `file-exists-p` for the given filename.

#### Scenario: Readable file exists
- **WHEN** `file-readable-p` is called on `/mtp::/Document/file.pdf` and the file exists
- **THEN** it returns t

#### Scenario: Nonexistent file is not readable
- **WHEN** `file-readable-p` is called on `/mtp::/NoSuchFile.txt` and the file does not exist
- **THEN** it returns nil

### Requirement: file-writable-p always returns t
`mtp-tramp-handle-file-writable-p` SHALL always return t regardless of the filename.

#### Scenario: Any MTP path is writable
- **WHEN** `file-writable-p` is called on any MTP path
- **THEN** it returns t

### Requirement: file-executable-p always returns nil
`mtp-tramp-handle-file-executable-p` SHALL always return nil regardless of the filename.

#### Scenario: No MTP file is executable
- **WHEN** `file-executable-p` is called on any MTP path
- **THEN** it returns nil
