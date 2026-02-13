## Purpose

The path-lookup-api capability provides a set of lookup functions to resolve paths and query the object tree structure on MTP devices. These functions enable Tramp handlers to navigate the file hierarchy by path and retrieve object metadata.

## Requirements

### Requirement: mtp-tramp-resolve-path returns object plist for existing path
`mtp-tramp-resolve-path` SHALL accept a path string, an object-tree hash table, and a path-index hash table. It SHALL return the full object plist for the given path if the path exists in the path-index, or nil if it does not.

#### Scenario: Resolve existing file path
- **WHEN** `mtp-tramp-resolve-path` is called with path `"/Document/Meeting Notes.pdf"` and hash tables containing that path
- **THEN** it returns the object plist with `:name` equal to `"Meeting Notes.pdf"` and all other object properties

#### Scenario: Resolve existing directory path
- **WHEN** `mtp-tramp-resolve-path` is called with path `"/Document"` and hash tables containing that path
- **THEN** it returns the object plist with `:name` equal to `"Document"` and `:type` equal to `dir`

#### Scenario: Resolve nonexistent path returns nil
- **WHEN** `mtp-tramp-resolve-path` is called with path `"/NoSuchFile.txt"` and hash tables that do not contain that path
- **THEN** it returns nil

### Requirement: mtp-tramp-object-id returns integer object-id for existing path
`mtp-tramp-object-id` SHALL accept a path string and a path-index hash table. It SHALL return the integer object-id for the given path if it exists in the path-index, or nil if it does not.

#### Scenario: Object-id for existing path
- **WHEN** `mtp-tramp-object-id` is called with path `"/Document"` and a path-index containing that path mapped to object-id 1
- **THEN** it returns the integer 1

#### Scenario: Object-id for nonexistent path
- **WHEN** `mtp-tramp-object-id` is called with path `"/Missing"` and a path-index that does not contain that path
- **THEN** it returns nil

### Requirement: mtp-tramp-children returns direct children of a directory
`mtp-tramp-children` SHALL accept a directory path string, an object-tree hash table, and a path-index hash table. It SHALL return a list of object plists for all objects whose `:parent-id` matches the object-id of the given directory. For the root path `"/"`, it SHALL return all objects with `:parent-id` equal to 0.

#### Scenario: Children of root directory
- **WHEN** `mtp-tramp-children` is called with path `"/"` and hash tables containing objects with `:parent-id` 0
- **THEN** it returns a list containing all root-level object plists

#### Scenario: Children of subdirectory
- **WHEN** `mtp-tramp-children` is called with path `"/Document"` where Document has object-id 1, and hash tables contain objects with `:parent-id` 1
- **THEN** it returns a list containing exactly those child object plists

#### Scenario: Children of empty directory
- **WHEN** `mtp-tramp-children` is called with path `"/INBOX"` where INBOX has object-id 4, and no objects in the hash tables have `:parent-id` 4
- **THEN** it returns nil

#### Scenario: Children of nonexistent directory
- **WHEN** `mtp-tramp-children` is called with path `"/NoSuchDir"` and hash tables that do not contain that path
- **THEN** it returns nil
