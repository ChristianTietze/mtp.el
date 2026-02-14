## Purpose

Provide dynamic module functions for directory listing and path resolution on MTP devices, enabling hierarchical file browsing without requiring separate CLI invocations per directory.

## Requirements

### Requirement: mtp-module-list-dir returns list of object plists

The function `mtp-module-list-dir` SHALL take three arguments: a `user-ptr` device handle, an integer storage-id, and an integer parent-id. It SHALL call `LIBMTP_Get_Files_And_Folders(dev, storage_id, parent_id)`, walk the returned linked list, convert each `LIBMTP_file_t` to an Elisp plist, free the C structs, and return a list of plists. Each plist SHALL contain exactly 7 keys: `:id` (integer), `:name` (string), `:size` (integer >= 0), `:type` (symbol `file` or `dir`), `:parent-id` (integer), `:storage-id` (integer), `:mtime` (integer, epoch seconds). `:type` SHALL be `dir` when `filetype == LIBMTP_FILETYPE_FOLDER`, and `file` otherwise. When the directory is empty, the function SHALL return nil. The function SHALL signal `file-error` if the device handle is not alive.

#### Scenario: list-dir returns plists with all 7 keys correctly typed

- **WHEN** `(mtp-module-list-dir handle storage-id 0)` is called on an open device with files at root
- **THEN** every element in the returned list is a plist with all 7 keys present: `:id` is an integer, `:name` is a string, `:size` is an integer >= 0, `:type` is the symbol `file` or `dir`, `:parent-id` is an integer, `:storage-id` is an integer, `:mtime` is an integer

#### Scenario: list-dir returns nil for empty directory

- **WHEN** `(mtp-module-list-dir handle storage-id parent-id)` is called for a directory that contains no objects
- **THEN** the function returns nil

#### Scenario: list-dir type is dir for folders

- **WHEN** `(mtp-module-list-dir handle storage-id 0)` returns plists and the device root contains folders
- **THEN** plists for folders have `:type` equal to the symbol `dir`

#### Scenario: list-dir type is file for non-folders

- **WHEN** `(mtp-module-list-dir handle storage-id 0)` returns plists and the device root contains non-folder objects
- **THEN** plists for non-folder objects have `:type` equal to the symbol `file`

#### Scenario: list-dir signals file-error on dead handle

- **WHEN** `(mtp-module-list-dir handle storage-id 0)` is called with a closed/dead device handle
- **THEN** a `file-error` is signaled

#### Scenario: Cross-verify list-dir root against CLI backend

- **WHEN** both `(mtp-module-list-dir handle storage-id 0)` and the CLI backend list the root directory of the same device
- **THEN** the set of names and types returned by the module matches the set returned by the CLI

### Requirement: mtp-module-resolve-path walks path components to find object

The function `mtp-module-resolve-path` SHALL take three arguments: a `user-ptr` device handle, an integer storage-id, and a string path. It SHALL split the path on `/`, start at parent-id 0, and for each component call `LIBMTP_Get_Files_And_Folders(dev, storage_id, parent_id)` scanning for a matching name. It SHALL return the final object's plist (same 7-key schema as list-dir), or nil if any component is not found. When storage-id is 0, the function SHALL search all storages at root level. The path `"/"` SHALL return nil (root is not an MTP object). Nonexistent paths SHALL return nil (not signal an error). The function SHALL signal `file-error` if the device handle is not alive.

#### Scenario: resolve-path for "/" returns nil

- **WHEN** `(mtp-module-resolve-path handle storage-id "/")` is called
- **THEN** the function returns nil

#### Scenario: resolve-path for existing top-level directory returns plist with type dir

- **WHEN** `(mtp-module-resolve-path handle storage-id "/Document")` is called and a folder named "Document" exists at root
- **THEN** the function returns a plist with `:type` equal to the symbol `dir` and `:name` equal to `"Document"`

#### Scenario: resolve-path for nonexistent path returns nil

- **WHEN** `(mtp-module-resolve-path handle storage-id "/nonexistent-path-xyz")` is called
- **THEN** the function returns nil (no error signaled)

#### Scenario: resolve-path round-trip consistency with list-dir

- **WHEN** `(mtp-module-list-dir handle storage-id 0)` returns objects at root
- **THEN** for every object, constructing path as `"/<name>"` and calling `(mtp-module-resolve-path handle storage-id path)` returns a plist whose `:id` matches the original object's `:id`

#### Scenario: resolve-path signals file-error on dead handle

- **WHEN** `(mtp-module-resolve-path handle storage-id "/anything")` is called with a closed/dead device handle
- **THEN** a `file-error` is signaled

### Requirement: mtp-module-get-metadata returns single object plist

The function `mtp-module-get-metadata` SHALL take two arguments: a `user-ptr` device handle and an integer object-id. It SHALL call `LIBMTP_Get_Filemetadata(dev, object_id)` and return a plist with the same 7-key schema (`:id`, `:name`, `:size`, `:type`, `:parent-id`, `:storage-id`, `:mtime`). It SHALL signal `file-error` if the object is not found or if the device handle is not alive.

#### Scenario: get-metadata returns valid plist for known object

- **WHEN** `(mtp-module-get-metadata handle object-id)` is called with an object-id obtained from list-dir
- **THEN** the returned plist has all 7 keys with correct types and the `:id` matches the queried object-id

#### Scenario: get-metadata signals file-error for nonexistent object

- **WHEN** `(mtp-module-get-metadata handle 999999999)` is called with an object-id that does not exist
- **THEN** a `file-error` is signaled

#### Scenario: get-metadata signals file-error on dead handle

- **WHEN** `(mtp-module-get-metadata handle object-id)` is called with a closed/dead device handle
- **THEN** a `file-error` is signaled

### Requirement: Linked list memory is freed after conversion

The `LIBMTP_file_t` linked list returned by `LIBMTP_Get_Files_And_Folders` SHALL be fully freed after converting to Elisp plists. Each node SHALL be freed individually (filename string and node struct) during the traversal. No C memory SHALL be leaked regardless of the number of entries returned.

#### Scenario: No memory leak on large directory listing

- **WHEN** `(mtp-module-list-dir handle storage-id parent-id)` is called on a directory with many entries
- **THEN** all C-side linked list nodes are freed after conversion (verified by code inspection; no runtime test)
