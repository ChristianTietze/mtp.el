## Context

The dynamic module (`mtp-module.c`) currently implements device lifecycle (detect/open/close), directory listing, path resolution, and metadata retrieval. File transfer is the next capability needed before the module backend can serve Tramp's `file-local-copy`, `copy-file`, and `write-region` handlers. The CLI backend performs transfers by spawning `mtp-getfile`/`mtp-sendfile` subprocesses; the module backend calls libmtp's C API directly through the persistent device connection.

Two libmtp functions are involved:
- `LIBMTP_Get_File_To_File(dev, object_id, local_path, callback, data)` — downloads object to local filesystem
- `LIBMTP_Send_File_From_File(dev, local_path, file_metadata, callback, data)` — uploads local file, populates `item_id` on the metadata struct

The existing `validate_alive_handle` helper, `make_file_plist` helper, and error signaling pattern from TASK-026/027 are reused.

## Goals / Non-Goals

**Goals:**
- Implement `mtp-module-get-file` that downloads an MTP object to a local path
- Implement `mtp-module-send-file` that uploads a local file to an MTP device and returns the new object ID
- Extract and report libmtp error stack messages on failure with identifying context
- Validate device handle liveness before each operation
- Integration tests that verify data integrity via SHA-256 and file size comparison

**Non-Goals:**
- Progress callbacks (both functions pass NULL for callback/data; progress reporting deferred to future work)
- Streaming writes or partial transfers
- Caching or batching of transfers
- FUSE fallback path (handled by the backend dispatch layer in TASK-030)

## Decisions

**D1: get-file returns LOCAL-PATH on success**

`mtp-module-get-file` returns the local-path string argument on success, matching the convention used by `tramp-handle-file-local-copy` which expects a path return. This allows callers to chain: `(let ((local (mtp-module-get-file handle id path))) ...)`. Alternative: return `t`. Rejected because the path return is more useful and matches Tramp expectations.

**D2: send-file accepts FILENAME as separate argument**

`mtp-module-send-file` takes `(HANDLE LOCAL-PATH PARENT-ID STORAGE-ID FILENAME)` where FILENAME is the target name on the device. The local path's basename is not used as the device filename because Tramp rename operations need to set a different name. Alternative: derive filename from `basename(local_path)`. Rejected because it prevents rename-via-copy patterns.

**D3: send-file uses stat() for filesize**

MTP requires declaring file size before upload. The function calls `stat(local_path)` to get `st_size` and sets it on the `LIBMTP_file_t` struct. If `stat()` fails (file not found, permission denied), `file-error` is signaled before any MTP call. Alternative: accept size as an Elisp argument. Rejected because it adds burden on callers and risks mismatch.

**D4: Error stack extraction into signal message**

On libmtp failure, the function calls `LIBMTP_Get_Errorstack(dev)`, walks the linked list concatenating messages (up to a 1024-byte buffer), includes the identifying ID (object-id for get-file, parent-id for send-file), signals `file-error`, then calls `LIBMTP_Clear_Errorstack(dev)`. This follows the pattern established in the TASK-026 design but now exercised on operations that can actually fail in practice.

**D5: send-file sets filetype to LIBMTP_FILETYPE_UNKNOWN**

The `LIBMTP_file_t` struct's `filetype` field is set to `LIBMTP_FILETYPE_UNKNOWN`, matching the CLI tool `mtp-send.c`. libmtp auto-detects the type from the filename extension. Alternative: map extensions to MTP filetypes in C. Rejected as unnecessary complexity.

**D6: Include `<sys/stat.h>` for stat()**

The send-file function needs `stat()` to determine file size. This is a POSIX standard header available on macOS and Linux. No portability concern.

## Risks / Trade-offs

**[Risk] Large file transfers block Emacs** → Mitigated by the fact that Tramp already blocks on subprocess I/O for the CLI backend; module transfers are faster (no process spawn overhead). Progress callbacks are a future enhancement.

**[Risk] stat() and LIBMTP_Send_File_From_File race condition** → If the file is modified between `stat()` and the actual upload, the declared size will mismatch the actual data. This is the same race that exists in the CLI tool. MTP devices typically reject or truncate. Acceptable for the use case (uploading temp files that Tramp controls).

**[Risk] Error stack buffer overflow** → The 1024-byte buffer for concatenated error messages could truncate long chains. Truncation is acceptable; the identifying ID is always included first.

**[Trade-off] NULL progress callbacks** → Simplifies implementation but means no progress indication for large files. Acceptable for v1; can add callback support later without API changes (the Elisp signature stays the same).
