## Context

`mtp-tramp-handle-write-region` and `mtp-tramp-handle-copy-file` are currently stubs returning nil. Without `write-region`, `save-buffer` on MTP-backed buffers fails. Without `copy-file` (local-to-device), users cannot copy local files to MTP devices.

The backend layer (`mtp-backend.el`) already has `mtp-backend-get-file` which wraps `mtp-getfile` via `call-process` with a separate stderr buffer. The upload function follows the same pattern, wrapping `mtp-sendfile`.

The Tramp layer (`mtp-tramp.el`) already has connection management, path resolution, object tree/path index caching, and cache rebuild infrastructure. The write handlers need to wire these together with the backend upload and then invalidate and rebuild the cache.

The `mtp-sendfile` CLI tool takes three positional arguments: `<local-path> <parent-id> <storage-id>`. This differs from `mtp-getfile` which takes `<object-id> <local-path>` — the upload requires the parent directory's object ID and storage ID rather than the file's own ID (since the file does not exist on the device yet).

## Goals / Non-Goals

**Goals:**
- Upload a local file to an MTP device given the parent directory's object ID and storage ID
- Save Emacs buffers to MTP paths via `write-region`
- Copy local files to MTP paths via `copy-file` (local-to-device direction only)
- Invalidate and rebuild the full cache after every write operation
- Signal clear errors on upload failure

**Non-Goals:**
- Device-to-local `copy-file` direction (already handled by `file-local-copy` in TASK-009)
- Device-to-device `copy-file` (deferred to TASK-016)
- Incremental/surgical cache mutation (full re-fetch is the strategy per SPEC Section 4.3)
- Streaming writes or partial uploads (MTP requires file size declared upfront; temp file handles this)
- Handling `APPEND` argument in `write-region` (MTP does not support appending)

## Decisions

**1. Backend function signature: `(mtp-backend-send-file program local-path parent-id storage-id)`**

Follows the established pattern where the program path is the first argument. The `mtp-sendfile` CLI takes three positional args: local-path, parent-id, storage-id. All integer arguments are converted to strings before passing to `call-process`. Returns `t` on success. Uses the same separate-stderr-file pattern as `mtp-backend-get-file`.

Alternative considered: passing a device plist. Rejected because `mtp-sendfile` does not accept device identifiers — it operates on the single connected MTP session.

**2. write-region: write to temp file first, then upload**

The handler writes the region to a temp file via `let-alist` / `write-region` to a local temp path, then calls `mtp-backend-send-file`. This matches the standard Tramp pattern (see `tramp-adb-handle-write-region` which writes to temp then pushes via `adb push`). The temp file is cleaned up after upload.

Alternative considered: writing directly to the device. Not possible with MTP — file size must be known upfront, and `mtp-sendfile` reads from a local file path.

**3. Resolve parent directory from destination path**

The destination Tramp path `/mtp::/Document/new.txt` needs the parent directory `/Document`'s object ID and storage ID. The handler strips the filename component via `file-name-directory`, normalizes the path, and looks up the parent in the path index. If the parent is the root (`/`), use parent-id 0 and the device's storage ID from the connection property. Storage ID for non-root parents comes from the parent object's `:storage-id` field.

**4. Cache invalidation: full re-fetch after write**

After a successful upload, the handler flushes Tramp file properties for the parent directory via `tramp-flush-file-properties`, then re-runs `mtp-backend-list-files`, rebuilds the object tree and path index, and stores them as connection properties. This is the strategy specified in SPEC Section 4.3 — full re-fetch is always correct.

Alternative considered: surgical cache insertion. Rejected because `mtp-sendfile` does not return the new object's ID or metadata, so we cannot construct the object plist without re-listing.

**5. copy-file: detect local-to-device direction and delegate to backend**

`mtp-tramp-handle-copy-file` checks whether the source is a local file (not a Tramp path). If so, it resolves the destination's parent directory, calls `mtp-backend-send-file` with the local source path, and invalidates the cache. The `ok-if-already-exists` check is performed by looking up the destination in the path index and signaling `file-already-exists` if found and the flag is nil.

## Risks / Trade-offs

**[Large file uploads block Emacs]** The `call-process` invocation is synchronous. → Acceptable for initial implementation. Same approach as `tramp-adb.el`. Async upload can be added as an optimization later.

**[Double disk usage for write-region]** The region is written to a temp file before upload, so both the temp file and the buffer content exist simultaneously. → Acceptable since individual files on Supernote devices are typically small (notes, PDFs). Temp file is cleaned up immediately after upload.

**[Full cache re-fetch on every write]** Uploading a single file triggers a full device scan. → Acceptable per SPEC Section 4.3. On the Supernote with ~2000 files, the re-fetch takes <2 seconds. Surgical cache mutation deferred to bridge backend.

**[Race condition with concurrent writes]** If multiple writes happen quickly, each triggers a full re-fetch. The last re-fetch wins, which is correct. No data loss risk since each write is atomic at the CLI level.
