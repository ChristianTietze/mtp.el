## Context

TASK-006a established two hash tables for MTP device file system state: `object-tree` (object-id to object plist) and `path-index` (absolute path string to object-id). These are built from the flat object list returned by `mtp-backend-list-files` and will be stored as Tramp connection properties per device.

Downstream Tramp handlers (TASK-008: file-exists-p, file-attributes, directory-files-and-attributes) need to resolve paths and enumerate directory contents. Rather than having each handler manipulate hash tables directly, a small lookup API provides a clean boundary.

## Goals / Non-Goals

**Goals:**
- Provide `mtp-tramp-resolve-path` to look up a path and return the full object plist
- Provide `mtp-tramp-object-id` as a convenience wrapper returning just the object-id integer
- Provide `mtp-tramp-children` to enumerate direct children of a directory
- All functions accept the hash tables as arguments for testability without Tramp connection state

**Non-Goals:**
- Connection lifecycle management (TASK-007)
- Tramp connection property storage/retrieval (TASK-007)
- Recursive directory listing or glob matching
- Cache invalidation or write operations

## Decisions

**Decision 1: Pass hash tables as arguments rather than reading Tramp connection properties**

The lookup functions accept `object-tree` and `path-index` as explicit parameters. This keeps them pure and testable without mocking Tramp internals. TASK-007 will wire these up by retrieving the hash tables from connection properties and passing them in.

Alternative: have each function call `tramp-get-connection-property` internally. Rejected because it couples lookup logic to Tramp state and makes unit testing harder.

**Decision 2: Children lookup via linear scan of object-tree**

`mtp-tramp-children` finds children by scanning the object-tree hash table for objects whose `:parent-id` matches the target directory's `:id`. This is O(n) over all objects on the device.

Alternative: build a parent-id index (hash-table mapping parent-id to list of child-ids) during TASK-006a. Rejected for now because typical MTP devices have hundreds to low thousands of objects, making O(n) scan fast enough. A parent-id index can be added later if profiling shows a need.

**Decision 3: Root directory special case in children**

The root directory "/" is not an actual MTP object -- it has no entry in the path-index. `mtp-tramp-children` handles "/" by returning all objects with `:parent-id` 0 (the root objects). For any other directory, it resolves the path to get the object-id, then filters by that parent-id.

## Risks / Trade-offs

**Linear scan for children on large devices**: Devices with tens of thousands of objects may see slower directory listings. Mitigation: add a parent-id index hash table in a future task if needed; the API signature does not need to change.

**Path normalization**: Callers must pass paths in the exact format stored in path-index (no trailing slashes for directories, leading slash always present). Mitigation: document the expected format; Tramp's localname extraction already normalizes paths.
