## Why

Opening files from MTP devices in Emacs buffers requires downloading them to a local temp file first. The `file-local-copy` Tramp handler is the fundamental operation that enables `insert-file-contents` (which the default `tramp-handle-insert-file-contents` delegates to), and without it, `find-file` on any `/mtp::/path` fails. This is a prerequisite for all read-based workflows (viewing PDFs, editing text files on-device).

## What Changes

- Add `mtp-backend-get-file` to `mtp-backend.el`: wraps `mtp-getfile` CLI tool via `call-process` with `(object-id local-path)` arguments, signals `file-error` on failure, returns local path on success
- Implement `mtp-tramp-handle-file-local-copy` in `mtp-tramp.el`: resolves Tramp filename to object ID via cached path index, creates temp file via `tramp-make-tramp-temp-file`, downloads via backend, returns local temp path
- Add ERT tests for both backend and Tramp handler (success and failure paths)

## Capabilities

### New Capabilities

- `file-download`: Backend file retrieval via `mtp-getfile` CLI tool and Tramp `file-local-copy` handler enabling file content access from MTP devices

### Modified Capabilities

## Impact

- `mtp-backend.el`: new public function `mtp-backend-get-file`
- `mtp-tramp.el`: replaces stub `mtp-tramp-handle-file-local-copy` with working implementation
- `test/mtp-test.el`: new test cases for download success and failure
- Unlocks: `insert-file-contents`, `find-file`, and all downstream read operations on MTP paths
