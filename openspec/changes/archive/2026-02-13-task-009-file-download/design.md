## Context

`mtp-tramp-handle-file-local-copy` is currently a stub returning nil. Without it, Tramp's default `insert-file-contents` handler cannot read file content from MTP devices, since it relies on `file-local-copy` to download the remote file to a local temp path first.

The backend layer (`mtp-backend.el`) already has `mtp-backend-detect` and `mtp-backend-list-files` which wrap CLI tools via `call-process`. The download function follows the same pattern, wrapping `mtp-getfile`.

The Tramp handler layer (`mtp-tramp.el`) already has connection management (`mtp-tramp-maybe-open-connection`), path resolution (`mtp-tramp-object-id`), and cached object trees. The `file-local-copy` handler wires these together with the backend download.

## Goals / Non-Goals

**Goals:**
- Download any file from an MTP device to a local temp file given its Tramp path
- Signal clear errors when the file does not exist or the CLI tool fails
- Follow existing patterns in both backend and Tramp layers for consistency

**Non-Goals:**
- Caching downloaded files across sessions (each `file-local-copy` call downloads fresh)
- Streaming or partial file downloads
- Progress reporting beyond `tramp-message` (no progress bars for large files)
- Upload (`write-region`) — that is TASK-012

## Decisions

**1. Backend function signature: `(mtp-backend-get-file program object-id local-path)`**

Follows the established pattern where the program path is passed as the first argument (matching `mtp-backend-detect` and `mtp-backend-list-files`). The `mtp-getfile` CLI tool takes two positional arguments: object-id and destination path. Using a stderr buffer to capture error output for inclusion in `file-error` signals.

Alternative considered: passing a device plist. Rejected because `mtp-getfile` does not take device identifiers — it operates on the single connected MTP session.

**2. Temp file creation via `tramp-make-tramp-temp-file`**

This is the standard Tramp mechanism for creating temp files associated with a connection vector. It handles cleanup on connection teardown and follows `tramp-adb.el` patterns exactly. The temp file is created before the download so the backend writes directly to it.

Alternative considered: `make-temp-file`. Rejected because Tramp manages temp file lifecycle and `tramp-make-tramp-temp-file` integrates with that.

**3. Error handling: signal `file-error` with stderr contents**

On non-zero exit from `mtp-getfile`, the backend collects stderr output and includes it in the `file-error` signal. This gives users actionable error messages. The Tramp handler additionally checks that the path resolves to an object ID before calling the backend, signaling `file-missing` for nonexistent paths.

**4. Separate stderr buffer in `call-process`**

Use `call-process` with a `(BUFFER STDERR-FILE)` destination to capture stdout and stderr separately. This allows the backend to return stderr content in error messages without it being mixed into any potential stdout output.

## Risks / Trade-offs

**[Large file downloads block Emacs]** The `call-process` call is synchronous, so downloading large files will block the Emacs UI. → Acceptable for initial implementation; async download can be added later as an optimization. This matches how `tramp-adb.el` handles file downloads.

**[Object ID staleness]** If the device is disconnected and reconnected between cache build and download, the object ID may be invalid. → The backend will return a non-zero exit code and the error will propagate. The user can retry, which triggers a fresh connection and cache rebuild.

**[Temp file cleanup]** If Emacs crashes during download, temp files may be left behind. → Standard OS temp directory cleanup handles this. Same risk exists with all Tramp methods.
