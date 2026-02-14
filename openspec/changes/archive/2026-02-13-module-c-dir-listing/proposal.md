## Why

The dynamic module backend (TASK-025, TASK-026) can detect, open, and query storage on MTP devices, but cannot yet list directory contents, resolve file paths, or retrieve object metadata. These are prerequisites for every file operation (transfer, delete, mkdir, rename) and for Tramp handler integration. Without them, the module backend is non-functional for actual file management.

## What Changes

- Add `mtp-module-list-dir` C function that calls `LIBMTP_Get_Files_And_Folders` and returns a list of 7-key object plists (`:id`, `:name`, `:size`, `:type`, `:parent-id`, `:storage-id`, `:mtime`)
- Add `mtp-module-resolve-path` C function that walks path components from root, querying each directory level via `LIBMTP_Get_Files_And_Folders`, returning the final object's plist or nil
- Add `mtp-module-get-metadata` C function that calls `LIBMTP_Get_Filemetadata` and returns a single object plist
- `:type` uses Elisp symbols `file` or `dir` (distinguished by `LIBMTP_FILETYPE_FOLDER`)
- The linked list returned by `LIBMTP_Get_Files_And_Folders` is freed after converting to Elisp plists
- `resolve-path` with `storage_id=0` searches all storages at root level
- Integration ERT tests validate plist schema, cross-verify against CLI, and confirm resolve-path round-trip consistency

## Capabilities

### New Capabilities
- `module-dir-listing`: Directory listing, path resolution, and object metadata retrieval via the dynamic module C backend

### Modified Capabilities

## Impact

- `mtp-module.c`: Three new C functions added, three new `defalias` registrations in `emacs_module_init`
- `test/mtp-test.el`: New integration tests (require real device) for plist schema, cross-verify, and round-trip consistency
- Unblocks TASK-028 (file transfer) and TASK-029 (delete/mkdir/move/rename)
