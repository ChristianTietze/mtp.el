## Why

TASK-006a built the object-tree and path-index hash tables from flat MTP object lists. Downstream Tramp handlers (file-exists-p, file-attributes, directory-files-and-attributes) need a clean API to query these data structures rather than manipulating hash tables directly.

## What Changes

- Add `mtp-tramp-resolve-path`: path string to object plist or nil, using the path-index hash table
- Add `mtp-tramp-children`: directory path to list of child object plists, by finding all objects whose parent-id matches the directory's object-id
- Add `mtp-tramp-object-id`: path to integer object-id or nil, convenience wrapper around path-index lookup
- Add ERT tests covering: resolve existing file, resolve directory, resolve nonexistent path returns nil, children of root, children of subdirectory, children of empty directory

## Capabilities

### New Capabilities
- `path-lookup-api`: Path resolution and child enumeration functions that read from the object-tree and path-index hash tables built by TASK-006a

### Modified Capabilities

## Impact

- `mtp-tramp.el`: three new public functions added
- `test/mtp-test.el`: six new ERT tests added
- No new dependencies; functions operate on hash tables already produced by `mtp-tramp-build-object-tree` and `mtp-tramp-build-path-index`
- Downstream consumers: TASK-008 (file-attributes, file-exists-p, directory-files-and-attributes handlers) will call these functions
