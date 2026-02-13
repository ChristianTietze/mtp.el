## Why

The Tramp handler alist (TASK-005) wired six cache-reading handlers as stubs that return nil via `ignore`. Until these handlers produce real data from the object-tree cache, no read path works: `file-exists-p`, `file-attributes`, `directory-files-and-attributes`, `file-readable-p`, `file-writable-p`, and `file-executable-p` all silently fail. This blocks Dired rendering, `find-file` completion, and every downstream Tramp default handler that depends on `file-attributes` (e.g., `file-directory-p`, `file-regular-p`, `insert-directory`).

## What Changes

- Implement `mtp-tramp-handle-file-attributes` to look up localname in the path index and return an 11-element attribute list per SPEC Section 5.10
- Implement `mtp-tramp-handle-file-exists-p` to return t/nil from the path index
- Implement `mtp-tramp-handle-directory-files-and-attributes` to return `((NAME . ATTRS) ...)` including "." and "..", respecting MATCH regexp and NOSORT
- Implement `mtp-tramp-handle-file-readable-p` delegating to `file-exists-p`
- Implement `mtp-tramp-handle-file-writable-p` returning t unconditionally
- Implement `mtp-tramp-handle-file-executable-p` returning nil unconditionally
- Replace all six stub definitions in `mtp-tramp.el` with working implementations
- Add ERT tests for each handler using fixture cache data

## Capabilities

### New Capabilities
- `file-attribute-handlers`: Tramp file-attribute and directory-listing handlers that read from the in-memory object-tree cache and return standard Emacs file attribute data

### Modified Capabilities

## Impact

- `mtp-tramp.el`: Six handler function bodies replaced (stubs become real implementations)
- `test/mtp-test.el`: New ERT tests for all six handlers
- Enables Dired to render MTP directories (via default `tramp-handle-insert-directory` calling `directory-files-and-attributes`)
- Unblocks all Tramp default handlers that depend on `file-attributes` (`file-directory-p`, `file-regular-p`, `file-newer-than-file-p`, etc.)
