## 1. Helper: file_t to plist conversion

- [x] 1.1 Add static helper `make_file_plist(env, LIBMTP_file_t*)` that converts a single `LIBMTP_file_t` to an Elisp plist with 7 keys (`:id`, `:name`, `:size`, `:type`, `:parent-id`, `:storage-id`, `:mtime`); maps `LIBMTP_FILETYPE_FOLDER` to symbol `dir`, all others to `file`
- [x] 1.2 Add static helper `validate_alive_handle(env, args[0])` that extracts `mtp_device_handle` from user-ptr and signals `file-error` if handle is null or dead; returns the handle pointer on success (deduplicates the alive check across all three new functions)

## 2. mtp-module-list-dir

- [x] 2.1 Implement `Fmtp_module_list_dir(env, nargs, args, data)`: validate handle, extract storage-id and parent-id integers, call `LIBMTP_Get_Files_And_Folders(dev, storage_id, parent_id)`, walk linked list converting each node via `make_file_plist`, free each `LIBMTP_file_t` node after conversion, return list of plists or nil for empty
- [x] 2.2 Register `mtp-module-list-dir` in `emacs_module_init` with min=3 max=3 args and docstring

## 3. mtp-module-get-metadata

- [x] 3.1 Implement `Fmtp_module_get_metadata(env, nargs, args, data)`: validate handle, extract object-id integer, call `LIBMTP_Get_Filemetadata(dev, object_id)`, convert via `make_file_plist`, free the returned `LIBMTP_file_t`, signal `file-error` if result is NULL
- [x] 3.2 Register `mtp-module-get-metadata` in `emacs_module_init` with min=2 max=2 args and docstring

## 4. mtp-module-resolve-path

- [x] 4.1 Implement `Fmtp_module_resolve_path(env, nargs, args, data)`: validate handle, extract storage-id and path string, return nil for `"/"`, split path on `/`, iterate components calling `LIBMTP_Get_Files_And_Folders` at each level scanning for name match, return final object's plist or nil if any component not found
- [x] 4.2 Register `mtp-module-resolve-path` in `emacs_module_init` with min=3 max=3 args and docstring

## 5. Integration tests

- [x] 5.1 Add ERT test `mtp-test-module-list-dir-schema`: skip-unless device, call list-dir at root, validate every plist has all 7 keys with correct types
- [x] 5.2 Add ERT test `mtp-test-module-list-dir-cli-cross-verify`: skip-unless device and CLI, list root via module and CLI, assert same set of names and types
- [x] 5.3 Add ERT test `mtp-test-module-resolve-path-root-nil`: skip-unless device, assert `(mtp-module-resolve-path handle sid "/")` returns nil
- [x] 5.4 Add ERT test `mtp-test-module-resolve-path-roundtrip`: skip-unless device, for each root object from list-dir construct `"/<name>"` and resolve-path it, assert `:id` matches
- [x] 5.5 Add ERT test `mtp-test-module-resolve-path-nonexistent`: skip-unless device, assert resolve-path for nonexistent path returns nil without error
- [x] 5.6 Add ERT test `mtp-test-module-get-metadata-valid`: skip-unless device, get object-id from list-dir, call get-metadata, validate 7-key plist and `:id` match
- [x] 5.7 Add ERT test `mtp-test-module-get-metadata-nonexistent`: skip-unless device, assert get-metadata with invalid object-id signals `file-error`

## 6. Build verification

- [x] 6.1 Run `make compile` to verify mtp-module.c compiles without warnings
- [x] 6.2 Run `make all` to verify full build (compile + lint + test) passes
