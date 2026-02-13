## Context

`mtp-tramp-handle-rename-file` is registered in the handler alist but currently stubs out as a no-op (`ignore`). The backend layer has working `get-file`, `send-file`, and `delete-file` functions. The Tramp layer has established patterns for path resolution, parent directory lookup, cache invalidation, and cross-device detection (see `copy-file` and `delete-file` handlers).

MTP protocol does not support path-based rename. The libmtp CLI tools (`mtp-getfile`, `mtp-sendfile`, `mtp-delfile`) do not expose `MoveObject` or `SetObjectPropValue`. Per DD-04, the MVP implements rename as copy+delete only, with the backend interface designed for the future bridge backend to add `MoveObject` support.

## Goals / Non-Goals

**Goals:**
- Dired `R` renames files and directories on MTP devices
- Same-directory rename (name change only) works
- Cross-directory move (different parent) works
- Cross-device rename (MTP-to-local, local-to-MTP) works via copy+delete at the Tramp level
- Cache is fully rebuilt after rename
- Backend interface supports future `MoveObject` optimization without Tramp handler changes

**Non-Goals:**
- `MoveObject` or `SetObjectPropValue` optimization (deferred to bridge backend, Phase 2)
- Directory rename (directories contain children; recursive move would require walking the tree, downloading/uploading each file, and recreating the directory structure -- deferred)
- Preserving object handles across rename (handles are ephemeral by design)

## Decisions

### Backend function signature

`(mtp-backend-rename-file PROGRAM-GET PROGRAM-SEND PROGRAM-DEL SOURCE-ID DEST-PARENT-ID DEST-STORAGE-ID NEW-NAME)`

Passes three program paths (getfile, sendfile, delfile) since the CLI implementation composes these three operations. The bridge backend would ignore these and use `MoveObject` directly. The alternative was passing a single device plist, but explicit program arguments match the established pattern in all other backend functions.

The NEW-NAME parameter is needed because `mtp-sendfile` names the uploaded file from the local file's basename. The backend renames the temp file to NEW-NAME before uploading, ensuring the correct filename appears on the device.

### Cross-device handling in Tramp handler

When one side is MTP and the other is local, the handler delegates to `copy-file` + `delete-file` rather than calling the backend rename function. This follows `tramp-adb.el`'s pattern and reuses the existing tested copy-file and delete-file handlers. The alternative of routing everything through the backend would require the backend to understand local filesystem operations.

### OK-IF-ALREADY-EXISTS handling

When the destination exists on the device and `ok-if-already-exists` is nil, signal `file-already-exists`. When non-nil, proceed with the upload (MTP creates a new object; the old object with the same name will coexist until cache rebuild reveals the new state). This matches the `copy-file` handler's existing behavior.

### Temp file management

The backend downloads to a temp file created via `make-temp-file`, renames it to NEW-NAME in the same temp directory (so `mtp-sendfile` uploads with the correct basename), uploads, then deletes the temp file in an `unwind-protect`. This ensures cleanup even on error.

## Risks / Trade-offs

- **Data loss on partial failure**: If upload succeeds but delete fails, the file exists in both locations. Mitigation: This is the safe failure mode -- user has two copies rather than zero. The cache rebuild will show both.
- **Performance**: Copy+delete requires downloading and re-uploading the entire file, which is slow for large files. Mitigation: This is inherent to the CLI backend approach (DD-04). The bridge backend will use `MoveObject` for O(1) rename.
- **Directory rename not supported**: Signaling an error on directory rename is a limitation. Mitigation: Dired's `R` on directories is uncommon for the target use case (Supernote file management). Can be added later as a recursive operation.
- **mtp-sendfile basename behavior**: The uploaded file takes its name from the local file's basename (DA-02). Mitigation: The backend renames the temp file before upload.
