## Context

`mtp-tramp-handle-copy-file` is registered in the handler alist and currently handles only the local-to-device direction (TASK-012). The function dispatches on `(tramp-tramp-file-p filename)` and `(tramp-tramp-file-p newname)` to detect copy direction, but only the `(not t1) t2` branch is implemented. The `t` fallback signals an unsupported-direction error.

The backend layer has working `mtp-backend-get-file` (download by object ID) and `mtp-backend-send-file` (upload to parent ID + storage ID). The Tramp layer has path resolution (`mtp-tramp-resolve-path`, `mtp-tramp-object-id`), cache refresh (`mtp-tramp--refresh-cache`), and parent directory lookup patterns established by TASK-012 and TASK-015.

The reference implementation `tramp-adb-handle-copy-file` handles all directions: same-device via `cp`, remote-to-local via `file-local-copy` + `rename-file`, and local-to-remote via `adb push`. It also handles KEEP-DATE by calling `tramp-compat-set-file-times` after the copy.

## Goals / Non-Goals

**Goals:**
- Dired `C` copies files from MTP device to local filesystem
- Dired `C` copies files between MTP paths (same device)
- Device-to-device copy across different MTP devices works (download to temp, upload to dest)
- KEEP-DATE argument preserves modification time on the destination after device-to-local copy
- `file-already-exists` signal works for all directions when OK-IF-ALREADY-EXISTS is nil
- Cache is rebuilt after any write direction (local-to-device and device-to-device)

**Non-Goals:**
- Directory copy (handled by `tramp-handle-copy-directory` which delegates to `copy-file` per-file)
- Streaming or incremental transfer optimization
- KEEP-DATE for device-to-device (MTP mtime is set by the device, not controllable via CLI)

## Decisions

### Direction dispatch structure

Keep the existing `cond` on `t1`/`t2` booleans and add the missing branches:
- `(t1 (not t2))` -- device-to-local: resolve source object ID, call `mtp-backend-get-file` with destination path, handle KEEP-DATE
- `(t1 t2)` -- device-to-device: download source to temp via `mtp-backend-get-file`, upload temp to destination via existing local-to-device logic (reuse the `(not t1) t2` path by recursing or extracting the upload logic)
- `(not t1) (not t2)` -- local-to-local: delegate to `tramp-run-real-handler`

The alternative was using `file-local-copy` + `rename-file` as `tramp-adb` does for the remote-to-local case. However, `mtp-backend-get-file` already accepts a destination path directly, making a temp+rename unnecessary for device-to-local. For device-to-device, a temp file is unavoidable since we need to cross two MTP sessions.

### KEEP-DATE implementation

After a device-to-local copy, call `set-file-times` on the destination with the source file's mtime from `file-attributes`. This follows the `tramp-adb` pattern of applying KEEP-DATE after the copy operation rather than during. For local-to-device, KEEP-DATE is a no-op since MTP devices set their own modification timestamps. For device-to-device, KEEP-DATE is a no-op since the destination is an MTP device.

### Already-exists checking for device-to-local

For device-to-local, use `file-exists-p` on the local destination (standard Emacs check). For device-to-device, check the destination's path-index as the local-to-device branch already does. This gives consistent behavior across all directions.

### Device-to-device via temp file

For device-to-device (same or different device), download to `tramp-make-tramp-temp-file`, then call the local-to-device upload path. Clean up the temp file in `unwind-protect`. This avoids duplicating upload logic and handles both same-device and cross-device cases identically, since MTP has no server-side copy anyway.

## Risks / Trade-offs

- **Performance for device-to-device**: Requires downloading then re-uploading the entire file through USB, which is inherently slow. Mitigation: MTP has no server-side copy operation, so this is the only possible approach.
- **KEEP-DATE accuracy**: MTP mtime from `mtp-files` output is parsed as integer seconds; sub-second precision is lost. Mitigation: Sufficient for file management use case. Tramp's own time handling uses `seconds-to-time` which preserves what we have.
- **Temp file disk space for device-to-device**: Large files require equivalent local temp space. Mitigation: Same constraint exists for rename-file (TASK-015) and `file-local-copy` (TASK-009). Users copying large files must have sufficient temp space.
