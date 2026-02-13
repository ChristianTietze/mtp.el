## ADDED Requirements

### Requirement: Build object-tree hash-table from flat object list
`mtp-tramp-build-object-tree` SHALL accept a list of object plists (as returned by `mtp-backend-list-files`) and return a hash-table mapping each object's `:id` (integer) to its full object plist. Every object in the input list SHALL be present in the resulting hash-table.

#### Scenario: All objects indexed by ID
- **WHEN** `mtp-tramp-build-object-tree` is called with a list of 14 object plists with distinct IDs
- **THEN** the returned hash-table has 14 entries and `gethash` with each object's `:id` returns the corresponding plist

#### Scenario: Empty object list produces empty hash-table
- **WHEN** `mtp-tramp-build-object-tree` is called with an empty list
- **THEN** the returned hash-table has zero entries

### Requirement: Build path-index hash-table by walking parent-id chains
`mtp-tramp-build-path-index` SHALL accept an object-tree hash-table (as returned by `mtp-tramp-build-object-tree`) and return two values: (1) a hash-table mapping absolute path strings to object-ids, and (2) a list of root object-ids. For each object, the function SHALL reconstruct the absolute path by walking parent-id references up to root (parent-id = 0), collecting name components, and joining them with "/" as separator with a leading "/".

#### Scenario: Root-level object path
- **WHEN** the object-tree contains an object with `:id` 1, `:name` "Document", and `:parent-id` 0
- **THEN** the path-index maps "/Document" to object-id 1

#### Scenario: One-level nested object path
- **WHEN** the object-tree contains a root folder `:id` 1, `:name` "Document", `:parent-id` 0 and a file `:id` 100, `:name` "Meeting Notes.pdf", `:parent-id` 1
- **THEN** the path-index maps "/Document/Meeting Notes.pdf" to object-id 100

#### Scenario: Deeply nested object path (10+ levels)
- **WHEN** the object-tree contains a chain of 12 nested directories with a file at the deepest level
- **THEN** the path-index maps the full 12-component path to the file's object-id

#### Scenario: Root objects list populated
- **WHEN** the object-tree contains 6 objects with `:parent-id` 0 and 8 objects with non-zero `:parent-id`
- **THEN** the returned root-objects list contains exactly the 6 root object-ids

### Requirement: Multiple storage areas coexist in unified index
When the object list contains objects with different `:storage-id` values, `mtp-tramp-build-object-tree` and `mtp-tramp-build-path-index` SHALL include all objects regardless of storage-id. Objects from different storage areas that share root-level naming SHALL each be reachable by their path.

#### Scenario: Objects from two storage areas indexed
- **WHEN** the object list contains objects with `:storage-id` #x00010001 and objects with `:storage-id` #x00020001
- **THEN** the object-tree contains all objects from both storage areas and the path-index maps paths for objects from both storage areas

### Requirement: Orphaned objects are excluded from path-index
If an object's parent-id chain references an object-id that does not exist in the object-tree (orphaned object), `mtp-tramp-build-path-index` SHALL skip that object. It SHALL NOT signal an error. The object SHALL still be present in the object-tree hash-table.

#### Scenario: Object with nonexistent parent skipped in path-index
- **WHEN** the object-tree contains an object with `:parent-id` 9999 and no object with `:id` 9999 exists
- **THEN** the path-index does not contain an entry for that object and the object-tree still contains the orphaned object by its `:id`

### Requirement: Path-index construction is O(n)
`mtp-tramp-build-path-index` SHALL compute each object's path at most once by memoizing resolved paths during the parent-chain walk. When a parent's path has already been resolved, the walk SHALL stop early and reuse the cached result.

#### Scenario: Memoization prevents redundant walks
- **WHEN** the object-tree contains 100 objects in a single chain (each object's parent is the previous one)
- **THEN** `mtp-tramp-build-path-index` completes without error and the path-index contains 100 entries with correct paths

### Requirement: Empty object-tree produces empty path-index
`mtp-tramp-build-path-index` SHALL return an empty hash-table and an empty root-objects list when given an empty object-tree hash-table.

#### Scenario: Empty input
- **WHEN** `mtp-tramp-build-path-index` is called with an empty hash-table
- **THEN** the returned path-index has zero entries and the root-objects list is nil
