## ADDED Requirements

### Requirement: Module connection open builds object cache

`mtp-tramp-maybe-open-connection` SHALL, when `mtp-backend-type` is `module`, after opening the device handle, recursively call `mtp-module-list-dir` starting from root (parent-id 0) to collect all objects. It SHALL pass the flat object list through `mtp-tramp-build-object-tree` and `mtp-tramp-build-path-index`, storing the results as connection properties `mtp-object-tree`, `mtp-path-index`, and `mtp-root-objects`.

#### Scenario: Module connection stores cache properties
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-maybe-open-connection` completes
- **THEN** connection properties `mtp-object-tree`, `mtp-path-index`, and `mtp-root-objects` are set, in addition to `mtp-device-handle` and `mtp-storage-id`

#### Scenario: Module cache contains all device objects
- **WHEN** `mtp-backend-type` is `module` and the device has objects in nested directories
- **THEN** `mtp-path-index` contains entries for all objects at all depths, not just root-level objects

### Requirement: Module list-all-objects recursively walks directories

A function `mtp-tramp--module-list-all-objects` SHALL accept a device handle and recursively call `mtp-module-list-dir` starting from root (parent-id 0, storage-id 0). For each returned object with `:type` `dir`, it SHALL recurse into that directory. It SHALL return a flat list of all object plists from all directories.

#### Scenario: Flat list includes objects at all depths
- **WHEN** `mtp-tramp--module-list-all-objects` is called on a device with nested directories
- **THEN** the returned list contains objects from root and all subdirectories

#### Scenario: Empty device returns nil
- **WHEN** `mtp-tramp--module-list-all-objects` is called on a device with no objects
- **THEN** the function returns nil

## MODIFIED Requirements

### Requirement: Module refresh-cache rebuilds object tree from device

`mtp-tramp--refresh-cache` SHALL, when backend type is `module`, call `mtp-tramp--module-list-all-objects` to collect all objects from the device, rebuild `mtp-object-tree` and `mtp-path-index` via `mtp-tramp-build-object-tree` and `mtp-tramp-build-path-index`, store them as connection properties, and flush Tramp file properties via `tramp-flush-directory-properties`.

#### Scenario: Module refresh-cache rebuilds cache
- **WHEN** backend type is `module` and `mtp-tramp--refresh-cache` is called
- **THEN** `mtp-object-tree` and `mtp-path-index` connection properties are rebuilt from device data and `tramp-flush-directory-properties` is called

### Requirement: file-attributes resolves via module backend

`mtp-tramp-handle-file-attributes` SHALL, when backend type is `module`, use the cached `mtp-path-index` and `mtp-object-tree` connection properties to look up the object by path and return an 11-element file attributes list. It SHALL NOT call `mtp-backend-resolve-path` or `mtp-backend-list-dir`. For root path "/", it SHALL return synthetic directory attributes without device queries.

#### Scenario: Module file-attributes for existing file
- **WHEN** backend type is `module` and `file-attributes` is called for an existing file path
- **THEN** the function returns an 11-element list with correct type (nil for file), size, and mode string, using only cached data

#### Scenario: Module file-attributes for nonexistent path
- **WHEN** backend type is `module` and `file-attributes` is called for a path that does not exist
- **THEN** the function returns nil

#### Scenario: Module file-attributes for root
- **WHEN** backend type is `module` and `file-attributes` is called for "/"
- **THEN** the function returns a directory attributes list without querying the device

### Requirement: file-exists-p resolves via module backend

`mtp-tramp-handle-file-exists-p` SHALL, when backend type is `module`, use the cached `mtp-path-index` to check path existence. It SHALL return t if the path exists in the index, nil otherwise. Root path "/" SHALL always return t. It SHALL NOT call `mtp-backend-resolve-path`.

#### Scenario: Module file-exists-p for existing file
- **WHEN** backend type is `module` and `file-exists-p` is called for a path that exists in cache
- **THEN** the function returns t

#### Scenario: Module file-exists-p for nonexistent path
- **WHEN** backend type is `module` and `file-exists-p` is called for a path that does not exist in cache
- **THEN** the function returns nil

### Requirement: directory-files-and-attributes uses module cache

`mtp-tramp-handle-directory-files-and-attributes` SHALL, when backend type is `module`, use the cached `mtp-object-tree` and `mtp-path-index` to enumerate children via `mtp-tramp-children`. It SHALL NOT call `mtp-backend-resolve-path` or `mtp-backend-list-dir`. It SHALL include "." and ".." entries and respect the `match`, `nosort`, and `count` parameters.

#### Scenario: Module directory listing at root
- **WHEN** backend type is `module` and `directory-files-and-attributes` is called for "/"
- **THEN** the function returns entries from the cached object tree with "." and ".." entries included

#### Scenario: Module directory listing with match filter
- **WHEN** backend type is `module` and `directory-files-and-attributes` is called with a match regexp
- **THEN** only entries whose names match the regexp are included (plus "." and "..")

### Requirement: file-name-all-completions uses module cache

`mtp-tramp-handle-file-name-all-completions` SHALL, when backend type is `module`, use the cached `mtp-object-tree` and `mtp-path-index` to enumerate children via `mtp-tramp-children`. It SHALL NOT call `mtp-backend-resolve-path` or `mtp-backend-list-dir`. Directory entries SHALL have trailing "/" appended.

#### Scenario: Module completions for directory
- **WHEN** backend type is `module` and `file-name-all-completions` is called with a prefix
- **THEN** matching child names are returned with "/" suffix for directories, using only cached data

### Requirement: file-local-copy uses module cache for resolve

`mtp-tramp-handle-file-local-copy` SHALL, when backend type is `module`, use the cached `mtp-path-index` to resolve the path to an object-id, then call `mtp-backend-get-file` (passing vec) to download. It SHALL NOT call `mtp-backend-resolve-path` for the lookup. It SHALL signal `file-missing` if the path does not exist in cache.

#### Scenario: Module file-local-copy for existing file
- **WHEN** backend type is `module` and `file-local-copy` is called for an existing file
- **THEN** the object-id is obtained from cache and the file is downloaded to a temp path

### Requirement: Module write operations rebuild cache after mutation

All module-path write handlers (`write-region`, `delete-file`, `delete-directory`, `make-directory`, `rename-file`, `copy-file` to device) SHALL call `mtp-tramp--refresh-cache` after the mutation completes. This rebuilds the cached object tree and path index from the device. Write handlers SHALL use the cache for pre-mutation lookups (resolving paths, finding parent-ids).

#### Scenario: Module write-region rebuilds cache
- **WHEN** backend type is `module` and `write-region` completes uploading a file
- **THEN** `mtp-tramp--refresh-cache` is called, rebuilding `mtp-object-tree` and `mtp-path-index` from device

#### Scenario: Module delete-file rebuilds cache
- **WHEN** backend type is `module` and `delete-file` completes deleting a file
- **THEN** `mtp-tramp--refresh-cache` is called, rebuilding the cache from device
