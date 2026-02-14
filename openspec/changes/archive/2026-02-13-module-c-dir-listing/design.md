## Context

The dynamic module (`mtp-module.c`) currently implements device lifecycle (detect, open, close, handle-alive-p, storage-info, debug-level) via TASK-025 and TASK-026. The next layer adds directory listing, path resolution, and object metadata retrieval, which are the foundation for all file operations and Tramp handler integration.

The module uses `LIBMTP_Open_Raw_Device_Uncached`, meaning no object cache exists on the C side. Each directory listing queries the device directly via `LIBMTP_Get_Files_And_Folders`. This is by design: per-directory queries are fast (O(entries) per level), and Tramp's built-in file property cache provides session-level caching at the handler layer.

The existing C code follows a consistent pattern: extract handle from `user-ptr`, validate it, call libmtp, convert C structs to Elisp plists via `env->funcall(list_func, ...)`, free C memory, return result.

## Goals / Non-Goals

**Goals:**
- Implement three C functions: `mtp-module-list-dir`, `mtp-module-resolve-path`, `mtp-module-get-metadata`
- Return object plists with exactly 7 keys matching the spec schema
- Free all libmtp-allocated linked list nodes after conversion to Elisp
- Handle `storage_id=0` at root level to search all storages
- Signal `file-error` with descriptive messages on failure
- Return nil (not error) for nonexistent paths in resolve-path

**Non-Goals:**
- Caching within the C module (Tramp handles caching)
- Recursive directory listing (callers compose from per-directory calls)
- File transfer, delete, mkdir, move (TASK-028, TASK-029)
- Elisp wrapper functions in `mtp-module.el` (TASK-030+)

## Decisions

### Convert LIBMTP_file_t linked list to Elisp list in a single pass

Walk the linked list once, converting each node to a plist and appending to a dynamically grown array, then call `(list ...)` once. Free each node after converting it.

**Alternative considered**: Build an Elisp list by consing from tail to head. Rejected because `LIBMTP_Get_Files_And_Folders` returns a singly-linked list in forward order, so we'd need to either reverse or double-pass. A single forward pass into a C array, then one `funcall(list, N, arr)` is simpler and produces correct ordering.

### Use LIBMTP_FILETYPE_FOLDER to distinguish :type

Map `filetype == LIBMTP_FILETYPE_FOLDER` to symbol `dir`, everything else to symbol `file`. This matches the two-value type scheme used throughout the Tramp handler layer.

### resolve-path returns nil for nonexistent paths (not an error)

The spec explicitly requires this: `resolve-path` for nonexistent returns nil. This is because Tramp's `file-exists-p` handler uses resolve-path and expects nil for missing files, not a signal. Only `get-metadata` signals `file-error` when the object ID is invalid.

### resolve-path "/" returns nil

The root of the device is not an object — it has no object ID, no metadata. Returning nil is consistent with the MTP object model where only actual files and folders have object handles.

### Dynamic array growth for list-dir results

Use `realloc` with doubling strategy for the `emacs_value` array during linked list traversal, since we don't know the count upfront. Start with capacity 64 (typical directory has fewer entries).

### Free linked list nodes individually during traversal

`LIBMTP_Get_Files_And_Folders` returns a linked list where each node was individually allocated. Walk the list, convert each node, call `LIBMTP_destroy_file_t` (or `free` the node), then advance. This prevents memory leaks even if the Elisp conversion signals an error partway through.

## Risks / Trade-offs

**storage_id=0 may not work on all devices** (DA-10) — If `LIBMTP_Get_Files_And_Folders` with `storage_id=0` does not enumerate across all storages on some devices, resolve-path at root will miss objects on secondary storages. Mitigation: `mtp-module-storage-info` provides the storage list, and callers can iterate explicitly. This can be addressed in the dispatch layer (TASK-030) if needed.

**Large directories could be slow** — A directory with thousands of entries requires that many plist allocations in a single C call. Mitigation: MTP devices (especially Supernote) typically have small directories. The per-directory model avoids the full-tree-at-once cost of the CLI backend.

**LIBMTP_destroy_file_t availability** — Some libmtp versions may not export `LIBMTP_destroy_file_t`. Mitigation: Fall back to manually freeing `filename` then `free(node)` if the destroy function is unavailable. The fields that need freeing are `filename` (strdup'd by libmtp) and the node itself.
