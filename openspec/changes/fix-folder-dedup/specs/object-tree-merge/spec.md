## ADDED Requirements

### Requirement: Preserve directory type on duplicate ID merge
The system SHALL preserve `:type 'dir` when overwriting an existing object tree entry that has `:type 'dir`, regardless of the incoming entry's type.

#### Scenario: Directory entry overwritten by file entry preserves type
- **WHEN** `mtp-tramp-build-object-tree` processes an object list where ID 123 appears twice, first with `:type 'dir` and second with `:type 'file`
- **THEN** the final object tree entry for ID 123 has `:type 'dir`

#### Scenario: Directory entry overwritten by directory entry remains directory
- **WHEN** `mtp-tramp-build-object-tree` processes an object list where ID 456 appears twice, both with `:type 'dir`
- **THEN** the final object tree entry for ID 456 has `:type 'dir`

#### Scenario: File entry overwritten by directory entry becomes directory
- **WHEN** `mtp-tramp-build-object-tree` processes an object list where ID 789 appears twice, first with `:type 'file` and second with `:type 'dir`
- **THEN** the final object tree entry for ID 789 has `:type 'dir`

#### Scenario: File entry overwritten by file entry remains file
- **WHEN** `mtp-tramp-build-object-tree` processes an object list where ID 101 appears twice, both with `:type 'file`
- **THEN** the final object tree entry for ID 101 has `:type 'file`

#### Scenario: Non-duplicate entries are unaffected
- **WHEN** `mtp-tramp-build-object-tree` processes an object list where each ID appears only once
- **THEN** each object tree entry has the type from its input object

### Requirement: Document append ordering contract
The system SHALL include comments in `mtp-tramp-maybe-open-connection` and `mtp-tramp--refresh-cache` explaining that `(append folders files)` order matters because `mtp-files` entries have authoritative metadata (storage-id, size, mtime) while `mtp-folders` entries may have placeholders.

#### Scenario: Ordering comment present in connection function
- **WHEN** reading the source of `mtp-tramp-maybe-open-connection`
- **THEN** a comment explains the `(append folders files)` ordering contract before the append operation

#### Scenario: Ordering comment present in refresh function
- **WHEN** reading the source of `mtp-tramp--refresh-cache`
- **THEN** a comment explains the `(append folders files)` ordering contract before the append operation
