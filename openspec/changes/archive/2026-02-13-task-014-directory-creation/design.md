## Context

The MTP Tramp integration currently has a stub `mtp-tramp-handle-make-directory` that calls `ignore`. The backend layer (`mtp-backend.el`) has no `mtp-backend-make-directory` function. The `mtp-newfolder` CLI tool from `libmtp` accepts three arguments: the folder name, the parent object ID, and the storage ID.

Existing patterns in the codebase: `mtp-backend-send-file` and `mtp-backend-delete-file` use `call-process` with a stderr temp file, returning structured results or signaling `file-error`. The Tramp handlers in `mtp-tramp.el` follow a consistent pattern: parse the file name via `with-parsed-tramp-file-name`, call `mtp-tramp-maybe-open-connection`, look up objects via path-index/object-tree, perform the operation, then call `mtp-tramp--refresh-cache`.

The `mtp-newfolder-program` customization variable already exists in `mtp.el`. The `declare-function` for it is not yet in `mtp-tramp.el`.

MTP is object-handle-based: creating a directory requires resolving the parent path to an integer object ID and storage ID, then passing those along with the folder name to `mtp-newfolder`. The root directory uses parent-id 0 with the device's storage-id from the device plist.

## Goals / Non-Goals

**Goals:**
- Implement `mtp-backend-make-directory` wrapping the `mtp-newfolder` CLI tool
- Implement `mtp-tramp-handle-make-directory` for single directory creation with cache invalidation
- Support the PARENTS flag by walking path components and creating each missing intermediate directory
- Signal appropriate errors when parent does not exist (without PARENTS) or name already exists
- Enable Dired `+` keybinding to work on MTP files

**Non-Goals:**
- FUSE backend path for directory creation
- Batch/atomic creation of multiple directories in one CLI call
- Permission or ownership settings on created directories (MTP does not support this)

## Decisions

### Backend function follows existing stderr pattern

`mtp-backend-make-directory` will use the same `call-process` + stderr temp file pattern as `mtp-backend-send-file` and `mtp-backend-delete-file`. The function takes `(program name parent-id storage-id)` and returns `t` on success.

Alternative considered: simpler pattern without stderr capture. Rejected for consistency with existing backend functions and because stderr output is valuable for diagnosing device-side errors.

### PARENTS flag walks path components creating each missing directory

When `mtp-tramp-handle-make-directory` is called with PARENTS non-nil, the handler normalizes the target path, splits it into components, and walks from the root. For each component, it checks the path-index: if the component exists (and is a directory), it continues. If missing, it creates the directory via the backend, refreshes the cache to get the new object ID, and continues walking. This ensures each intermediate directory gets a valid object ID and storage ID for the next level.

Alternative considered: collecting all missing components and creating them in one pass without intermediate cache refreshes. Rejected because each `mtp-newfolder` call needs the parent-id of the just-created directory, which is only available after refreshing the cache to pick up the new object.

### Signal file-already-exists when target already exists

When `make-directory` is called for a path that already exists in the path-index (without PARENTS), the handler signals `file-already-exists`. With PARENTS, existing directories are silently skipped (matching standard Emacs `make-directory` behavior where `mkdir -p` succeeds if the directory already exists).

### Single cache refresh per directory created

Each individual `mtp-newfolder` call is followed by a cache refresh. For PARENTS mode creating multiple intermediate directories, this means multiple refreshes. This is correct because each subsequent creation needs the parent-id from the newly created directory. The cost is acceptable given that directory creation is an infrequent operation and MTP CLI latency dominates.

### Parent resolution reuses existing patterns

Parent path resolution follows the same pattern used in `mtp-tramp-handle-copy-file` and `mtp-tramp-handle-write-region`: extract the parent path via `file-name-directory` + `directory-file-name`, normalize it, and look up in path-index. Root (parent-path "/") uses parent-id 0 and device storage-id.

## Risks / Trade-offs

[Multiple cache refreshes for PARENTS mode] Creating a deep directory hierarchy (e.g., `/a/b/c/d/`) with all components missing requires N separate `mtp-files` calls. -> Mitigation: directory creation is rare and typically shallow (1-2 levels). The future bridge backend can optimize this.

[Object handle staleness after intermediate creation] Between creating directory A and directory B (child of A), the cache refresh should pick up A's new object ID. If the device is slow to reflect the new object, the subsequent lookup may fail. -> Mitigation: `mtp-files` is synchronous and should reflect all committed objects. If a race occurs, the error will surface clearly.

[Name collision with existing file] If a file (not directory) exists at the target path and PARENTS is set, the handler will skip it as "existing" but the subsequent operations may fail. -> Mitigation: the handler checks the type of the existing object and signals `file-error` if it is not a directory.
