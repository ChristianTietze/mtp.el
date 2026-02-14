## Context

`mtp-tramp.el` implements all Tramp file operation handlers for the MTP method. Currently, every handler assumes the CLI backend: it reads from the object-tree and path-index hash tables built during `mtp-tramp-maybe-open-connection`, and calls CLI programs (`mtp-getfile-program`, etc.) for mutations.

TASK-030 added a dispatch layer in `mtp-backend.el` with module-aware wrappers for every operation. The dispatch functions accept an optional `vec` parameter for extracting the device handle from connection properties. The module C code (`mtp-module.c`) provides persistent connections, per-directory listing, path resolution, and all mutation operations.

This task wires the module backend through the Tramp handler layer. The CLI path is completely unchanged. Each handler gains a branch on the `mtp-backend-type` connection property stored during connection open.

## Goals / Non-Goals

**Goals:**
- Every Tramp handler works with both CLI and module backends
- Connection open stores `mtp-backend-type`, device handle, and storage-id as connection properties
- Module path avoids full file listing (no object tree / path index)
- `mtp-disconnect` releases module device handle
- `file-system-info` returns live storage data from device in module mode
- Full Dired browsing, copy, delete, rename cycle works via module backend
- Existing CLI tests continue to pass unchanged
- New ERT tests cover module code path with mocked module functions

**Non-Goals:**
- Changes to `mtp-backend.el` dispatch layer (already complete from TASK-030)
- Changes to `mtp-module.c` (all needed C functions exist)
- Module-specific caching strategy (Tramp's built-in file property cache suffices)
- Performance optimization of module path (correctness first)

## Decisions

### D1: Backend branching via connection property

Each handler checks `(tramp-get-connection-property vec "mtp-backend-type")`. If `module`, it uses dispatch functions. If `cli` (or absent), it uses the existing code path unchanged.

**Rationale**: Connection property is set once during `mtp-tramp-maybe-open-connection` and is the canonical source of truth for the connection's backend. Checking the global `mtp-backend-type` variable would be wrong because it can be dynamically bound for cross-backend testing.

**Alternative considered**: Separate handler alists for module vs CLI. Rejected because it would duplicate the handler registration logic and make the code harder to maintain.

### D2: Module connection open sequence

`mtp-tramp-maybe-open-connection` module path: detect devices -> match host -> `mtp-backend-open` with bus/devnum -> `mtp-module-storage-info` to get storage-id -> store connection properties (`mtp-device-handle`, `mtp-storage-id`, `mtp-backend-type` = `module`, `mtp-device`).

No object tree or path index is built. The module resolves paths on-demand via `mtp-backend-resolve-path`.

**Rationale**: The module has persistent connections and per-directory listing. Building a full object tree would defeat the purpose of the module backend.

### D3: Module path resolution pattern

Read-only handlers (`file-attributes`, `file-exists-p`, `directory-files-and-attributes`, `file-name-all-completions`) use `mtp-backend-resolve-path` to convert paths to object-ids, and `mtp-backend-list-dir` to enumerate directory contents.

For root path "/", resolve-path is skipped (object-id 0 represents root). For `list-dir` at root, object-id 0 is passed.

**Rationale**: The module's `mtp-module-resolve-path` walks the MTP object tree on-device, returning the object-id for a given path. `mtp-module-list-dir` returns child object plists for a given parent object-id. These map directly to what the handlers need.

### D4: Module mutation handlers use dispatch wrappers

Write handlers (`write-region`, `copy-file`, `delete-file`, `delete-directory`, `make-directory`, `rename-file`, `file-local-copy`) call the existing `mtp-backend-*` dispatch functions, passing `vec` so the dispatch layer can extract the device handle.

**Rationale**: The dispatch functions already handle the module/CLI branching internally. The Tramp handler just needs to pass `vec` as an extra argument. This avoids duplicating handle extraction logic in every handler.

### D5: Module refresh-cache is a no-op

`mtp-tramp--refresh-cache` checks `mtp-backend-type` connection property. For module, it only flushes Tramp file properties (via `tramp-flush-directory-properties`). For CLI, it does the full re-listing as before.

**Rationale**: The module queries the device directly on each operation. There is no object tree to rebuild. Flushing Tramp's file property cache is sufficient to ensure subsequent handler calls get fresh data.

### D6: file-system-info live query for module

Module path calls `mtp-module-storage-info` directly (not through a dispatch wrapper, since there is none) to get live storage capacity and free space from the device.

**Rationale**: The CLI path returns cached values from the device plist (set at connection open time). The module can query live values since it has a persistent connection. Adding a dispatch wrapper for this single use is unnecessary overhead.

### D7: mtp-disconnect module handle cleanup

`mtp-disconnect` in `mtp.el` checks if backend type is `module` before calling `mtp-backend-close` with the stored device handle. Logs "MTP [module]: released device handle" at tramp-message level 3.

**Rationale**: The module holds a persistent USB connection. Failing to close it would leave the device locked, preventing other applications from accessing it.

## Risks / Trade-offs

**Module path error handling differs from CLI** (R1) -- Module functions signal `file-error` directly from C code, while CLI path checks exit codes and stderr. Mitigation: Both paths ultimately signal `file-error`, so handler-level error handling is consistent.

**No object tree means no descendant traversal for recursive delete** (R2) -- The CLI path uses `mtp-tramp--collect-descendants` which walks the in-memory object tree. The module path must use `mtp-backend-list-dir` recursively to collect descendants. Mitigation: Implement recursive `list-dir` collection in the module delete-directory handler.

**Storage-id may vary across storages** (R3) -- The module path stores a single `mtp-storage-id` from the first storage returned by `mtp-module-storage-info`. Devices with multiple storages may need the correct storage-id per path. Mitigation: `mtp-backend-resolve-path` returns the object-id which implicitly belongs to the correct storage. For root-level operations, the primary storage-id is appropriate.

**Connection property "mtp-backend-type" persistence** (R4) -- If the connection is reused after a reconnection, the backend type must be re-set. Mitigation: `mtp-tramp-maybe-open-connection` always sets all connection properties when creating a new process, so reconnection is handled correctly.
