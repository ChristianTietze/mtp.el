## Context

The CLI backend pre-fetches all objects into two hash tables on connect:

- `mtp-object-tree` — hash-table: object-id → object plist
- `mtp-path-index` — hash-table: absolute-path → object-id

All Tramp handler reads are O(1) hash lookups. Write operations call `mtp-tramp--refresh-cache` which re-lists all files and rebuilds both tables.

The module backend stores only a device handle and storage-id on connect. Every handler call invokes `mtp-backend-resolve-path` or `mtp-backend-list-dir` over USB. A single `file-attributes` call makes 3 USB round-trips. Opening a directory with N files triggers O(N) device calls from individual handler invocations (file-exists-p, file-readable-p, etc.) beyond the initial directory-files-and-attributes.

Both `mtp-tramp-build-object-tree` and `mtp-tramp-build-path-index` already exist and operate on flat object plists — they are backend-agnostic.

## Goals / Non-Goals

**Goals:**

- Module backend reads served from cached hash tables, matching CLI backend performance
- Cache built on connect using recursive `mtp-module-list-dir` calls
- Write operations invalidate cache and rebuild from device, same as CLI
- `mtp-tramp--refresh-cache` for module backend rebuilds cache instead of just flushing Tramp properties

**Non-Goals:**

- Lazy/incremental caching (populate subtrees on first access) — simpler to match CLI's full-fetch approach
- Changing the C module API
- Changing CLI backend behavior

## Decisions

### Reuse existing cache infrastructure

The module connect path will populate the same `mtp-object-tree`, `mtp-path-index`, and `mtp-root-objects` connection properties that CLI uses. `mtp-tramp--module-resolve` and `mtp-tramp--module-list-children` become hash table lookups instead of device calls.

**Alternative considered**: Separate cache data structures for module. Rejected — the existing hash tables and lookup functions (`mtp-tramp-resolve-path`, `mtp-tramp-children`) work with any flat object plist list. No reason to duplicate.

### Recursive list-dir to collect all objects

A new function `mtp-tramp--module-list-all-objects` will recursively call `mtp-module-list-dir` starting from root (parent-id 0), descending into directories, and return a flat list of all object plists. This flat list feeds directly into `mtp-tramp-build-object-tree` and `mtp-tramp-build-path-index`.

**Alternative considered**: Single flat listing API in C module. Rejected — `LIBMTP_Get_Files_And_Folders` is inherently per-directory; a C-level recursive walk would duplicate the Elisp logic. The number of USB calls equals the number of directories (not files), which is acceptable.

### Module handlers switch to cache lookups

After cache is built, `mtp-tramp--module-resolve` returns `(gethash path path-index)` and `mtp-tramp--module-list-children` returns `(mtp-tramp-children object-tree path-index path)`. The `mtp-tramp--module-backend-p` guard stays, but the dispatch body changes from device calls to cache reads.

Write operations (`write-region`, `delete-file`, `delete-directory`, `make-directory`, `rename-file`, `copy-file` into device) call `mtp-tramp--refresh-cache` after mutation — which now rebuilds the module cache from device rather than just flushing Tramp properties.

### Cache rebuild on refresh

`mtp-tramp--refresh-cache` for module backend will: (1) call `mtp-tramp--module-list-all-objects` to get fresh data from device, (2) rebuild object-tree and path-index, (3) store as connection properties, (4) flush Tramp file properties. This replaces the current module path which only calls `tramp-flush-directory-properties`.

## Risks / Trade-offs

**[Risk] Initial connect slower for module** → The module backend currently connects without listing files. With caching, connect will take as long as CLI (one `list-dir` call per directory). This is the correct trade-off: slower connect for instant reads. Typical Supernote has ~10-20 directories, so the recursive walk is fast.

**[Risk] Stale cache after external device changes** → Same as CLI backend: if files are modified outside Emacs, cache is stale until `mtp-refresh-cache`. Acceptable — MTP is single-session, so external changes are unlikely while connected.

**[Risk] Write-then-read requires full rebuild** → Each write operation rebuilds the entire cache. For batch operations this is expensive but matches CLI behavior. Future optimization (targeted cache updates) is a non-goal for this change.
