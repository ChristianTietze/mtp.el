## Why

Tramp handlers need O(1) path-to-object resolution for every file operation (attributes, exists, directory listing, completions). The backend (`mtp-backend-list-files`) returns a flat list of object plists with parent-id references. Without an indexed tree structure, every path lookup would require O(n) scanning and recursive parent-chain walking. This is the foundational caching layer that all read handlers depend on (SPEC Section 4.3).

## What Changes

- Add `mtp-tramp-build-object-tree` function in `mtp-tramp.el` that takes a flat object list and returns a hash-table mapping object-id (integer) to object plist
- Add `mtp-tramp-build-path-index` function in `mtp-tramp.el` that takes an object-tree hash-table and returns a hash-table mapping absolute path string to object-id, built by walking parent-id chains from each object to root (parent-id = 0)
- Root objects (parent-id = 0) map to `"/<name>"`; nested objects map to `"/Parent/Child/name"`
- Handle multiple storage areas (objects with different storage-ids coexist in the same tree)
- Add ERT tests with fixture data representing a realistic directory tree

## Capabilities

### New Capabilities
- `object-tree-indexing`: Build object-tree and path-index hash tables from flat object list, with parent-chain walking for path reconstruction

### Modified Capabilities

## Impact

- `mtp-tramp.el`: Two new public functions added (`mtp-tramp-build-object-tree`, `mtp-tramp-build-path-index`)
- `test/mtp-test.el`: New ERT tests with in-code fixture object lists
- No new external dependencies
- Downstream consumers: `mtp-tramp-maybe-open-connection` (TASK-007) will call these functions to populate Tramp connection properties; all read handlers (TASK-008+) depend on the resulting hash tables
