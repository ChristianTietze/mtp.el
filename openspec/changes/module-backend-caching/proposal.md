## Why

The module backend calls the device over USB for every `resolve-path` and `list-dir` operation. A single `file-attributes` call triggers 3 USB round-trips (resolve file, resolve parent, list parent's children). Opening a Dired buffer on a directory with N files causes O(N) device calls, making it visibly slow. The CLI backend is near-instant because it pre-fetches the entire file tree into hash tables on connect.

## What Changes

- Build `mtp-object-tree` and `mtp-path-index` hash tables on module connection open, populated from recursive `mtp-module-list-dir` calls
- Route all read-path module handler dispatches through the cached hash tables instead of per-call device queries
- Invalidate and rebuild cache on write operations (send, delete, mkdir, rename) — same pattern the CLI backend already uses
- `mtp-tramp--refresh-cache` for module backend rebuilds the hash tables from device

## Capabilities

### New Capabilities

### Modified Capabilities

- `tramp-module-dispatch`: Module handlers use cached object tree and path index instead of per-operation device calls. Connection open builds the cache. Write operations invalidate and rebuild it.

## Impact

- `lisp/mtp-tramp.el` — module path in `mtp-tramp-maybe-open-connection` builds cache; all `mtp-tramp--module-resolve` / `mtp-tramp--module-list-children` become cache lookups; write handlers call cache invalidation
- No API changes — all dispatch functions keep the same signatures
- No C module changes — `mtp-module-list-dir` and `mtp-module-resolve-path` are unchanged, just called differently (bulk at connect vs per-operation)
