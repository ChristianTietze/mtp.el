## Context

`mtp-backend-list-files` returns a flat list of object plists, each containing `:id`, `:name`, `:parent-id`, `:storage-id`, `:size`, `:type`, and `:mtime`. MTP objects reference their parent by integer ID (parent-id = 0 means root of storage). Tramp file operations receive absolute path strings like `/Document/subfolder/file.pdf` and need to resolve them to object plists in O(1).

Currently `mtp-tramp.el` has stub handlers. This change adds the indexing layer between the flat backend output and the Tramp handlers. Per SPEC Section 4.3, two hash tables are stored as Tramp connection properties: `"mtp-object-tree"` (id -> plist) and `"mtp-path-index"` (path -> id). A third connection property `"mtp-root-objects"` holds root-level object IDs.

## Goals / Non-Goals

**Goals:**
- Build `mtp-object-tree` hash-table from flat object list in O(n)
- Build `mtp-path-index` hash-table by walking parent-id chains in O(n) total
- Identify and collect root objects (parent-id = 0) into a list
- Handle objects across multiple storage-ids in a single unified tree
- Return all three data structures for the caller to store as connection properties

**Non-Goals:**
- Storing the hash tables as Tramp connection properties (TASK-007 responsibility)
- Path lookup/resolution API functions (TASK-006b)
- Cache invalidation or re-fetch logic (TASK-012)
- Per-directory listing or incremental tree updates

## Decisions

**Decision 1: Single pass for object-tree, two-pass for path-index**

Build `mtp-object-tree` in a single pass over the flat list (insert each object by ID). Then build `mtp-path-index` by iterating over all objects, walking parent-id chains via the object-tree hash to reconstruct full paths. The parent-chain walk is bounded by tree depth (typically <20 levels on real devices), making total path-index construction O(n * d) where d is max depth, effectively O(n).

Alternative considered: building paths during a depth-first tree traversal. Rejected because the flat list has no guaranteed order (children may appear before parents), requiring a sort or multiple passes anyway. The parent-chain walk approach works regardless of input order.

**Decision 2: Two separate functions, not one combined function**

`mtp-tramp-build-object-tree` returns the id->plist hash-table. `mtp-tramp-build-path-index` takes that hash-table and returns the path->id hash-table plus root-objects list. This separation allows testing each independently and matches the SPEC's conceptual split.

**Decision 3: Path format uses forward slashes with leading slash**

Root objects produce `"/Name"`. Nested objects produce `"/Parent/Child/Name"`. Directories and files use identical path format (no trailing slash for directories). This matches how Tramp localnames arrive in handlers.

**Decision 4: Memoize path computation during index build**

During `mtp-tramp-build-path-index`, cache each object's resolved path in a temporary hash-table keyed by object-id. When walking a parent chain, if the parent's path is already resolved, stop early. This guarantees each object's path is computed exactly once, achieving true O(n) over the full build.

## Risks / Trade-offs

**[Orphaned objects]** If an object references a parent-id that does not exist in the object-tree, the parent chain cannot be fully resolved. Mitigation: skip orphaned objects during path-index build. They will not be reachable by path, which is correct behavior since their location is indeterminate.

**[Hash table sizing]** Emacs hash tables resize automatically. The initial size hint is set to the object count for `mtp-object-tree` and `mtp-path-index` to avoid unnecessary resizing. For typical Supernote devices (hundreds to low thousands of files), this is negligible.

**[Duplicate paths]** MTP allows sibling objects with identical names (same parent-id, same name). This is rare in practice. The last-wins policy in hash-table insertion is acceptable for MVP. The SPEC does not address this case.
