## Context

The MTP Tramp integration currently has stub implementations for `delete-file` and `delete-directory` handlers that do nothing (both call `ignore`). The backend layer (`mtp-backend.el`) has no `mtp-backend-delete-file` function yet. The `mtp-delfile` CLI tool from `libmtp` accepts a single object ID argument and deletes that object from the device.

Existing patterns in the codebase: `mtp-backend-get-file` and `mtp-backend-send-file` use `call-process` with a stderr temp file, returning structured results or signaling `file-error`. The Tramp handlers in `mtp-tramp.el` follow a consistent pattern: parse the file name via `with-parsed-tramp-file-name`, call `mtp-tramp-maybe-open-connection`, look up objects via path-index/object-tree, perform the operation, then call `mtp-tramp--refresh-cache` to rebuild the cache.

MTP is object-handle-based: deletion requires resolving a path to an integer object ID, then passing that ID to `mtp-delfile`. MTP has no recursive delete -- each object must be deleted individually.

## Goals / Non-Goals

**Goals:**
- Implement `mtp-backend-delete-file` wrapping the `mtp-delfile` CLI tool
- Implement `mtp-tramp-handle-delete-file` for single file deletion with cache invalidation
- Implement `mtp-tramp-handle-delete-directory` supporting both empty and recursive directory deletion
- Signal appropriate errors for nonexistent objects
- Enable Dired `D` keybinding to work on MTP files

**Non-Goals:**
- Trash support (the `trash` parameter is accepted but ignored per MTP protocol limitations)
- Undo/recovery of deleted files
- Optimized batch deletion (each object deleted individually via separate CLI calls)
- FUSE backend path for deletion

## Decisions

### Backend function follows existing stderr pattern

`mtp-backend-delete-file` will use the same `call-process` + stderr temp file pattern as `mtp-backend-get-file` and `mtp-backend-send-file`. The function takes `(program object-id)` and returns `t` on success.

Alternative considered: simpler pattern without stderr capture. Rejected because stderr output is valuable for diagnosing device-side errors, and consistency with existing functions reduces cognitive overhead.

### Recursive deletion uses depth-first traversal from object tree

For `delete-directory` with the RECURSIVE flag, the handler walks the in-memory object tree to collect all descendant objects, sorts them depth-first (deepest children first), then deletes each one individually via `mtp-backend-delete-file` before deleting the directory itself. This avoids issues with parent-before-child deletion order which would orphan children on the device.

Alternative considered: rely on `mtp-delfile` to handle children automatically. Rejected because `mtp-delfile` from `libmtp` does not recursively delete -- it only removes the specified object ID.

### Non-recursive delete-directory signals error on non-empty

When `delete-directory` is called without the RECURSIVE flag on a non-empty directory, the handler signals `file-error` with "Directory not empty". This matches standard Emacs `delete-directory` behavior.

### Single cache refresh after all deletions

For recursive directory deletion involving multiple objects, the handler calls `mtp-tramp--refresh-cache` once after all deletions complete, not after each individual deletion. This minimizes expensive `mtp-files` CLI calls.

### Descendant collection via parent-id matching

Descendants are collected by walking the object-tree hash-table, matching objects whose parent-id chain leads to the target directory. This reuses the existing object-tree structure rather than introducing new data structures.

## Risks / Trade-offs

[Partial deletion on recursive failure] If deletion fails midway through a recursive delete (e.g., device disconnects), some children may be deleted but not others, and the directory itself may remain. -> Mitigation: cache refresh after any error will reflect actual device state. No rollback is possible with MTP.

[Performance on large directory trees] Each object requires a separate `mtp-delfile` CLI invocation. A directory with hundreds of files will be slow. -> Mitigation: this is inherent to the MTP CLI approach. The future bridge backend can batch operations. Tramp progress reporting will keep the user informed.

[Object handle staleness] If handles changed between cache build and delete call, `mtp-delfile` will fail. -> Mitigation: signal error and let user retry, which triggers a fresh cache build via reconnection.
