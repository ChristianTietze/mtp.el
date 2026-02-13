## 1. Backend Delete Function

- [ ] 1.1 Implement `mtp-backend-delete-file` in `mtp-backend.el` using `call-process` + stderr temp file pattern; accepts `(program object-id)`, calls `mtp-delfile` with object-id as string, returns `t` on success, signals `file-error` with stderr on non-zero exit
- [ ] 1.2 Add `declare-function` for `mtp-delfile-program` in `mtp-tramp.el` if not already present

## 2. Tramp delete-file Handler

- [ ] 2.1 Implement `mtp-tramp-handle-delete-file` in `mtp-tramp.el`: parse file name, open connection, resolve path to object ID via path-index, signal `file-error` if not found, call `mtp-backend-delete-file` with `mtp-delfile-program` and object ID, call `mtp-tramp--refresh-cache`

## 3. Tramp delete-directory Handler

- [ ] 3.1 Implement helper function to collect all descendant object IDs depth-first from the object tree given a parent object ID
- [ ] 3.2 Implement `mtp-tramp-handle-delete-directory` in `mtp-tramp.el`: parse directory name, open connection, resolve path to object ID, signal `file-error` if not found; without RECURSIVE flag check for children and signal "Directory not empty" if non-empty; with RECURSIVE flag collect descendants depth-first and delete each via backend, then delete directory itself, then refresh cache once

## 4. Tests

- [ ] 4.1 Add ERT test for `mtp-backend-delete-file` success case: mock `call-process` to return 0, verify returns `t`
- [ ] 4.2 Add ERT test for `mtp-backend-delete-file` error case: mock `call-process` to return non-zero, verify signals `file-error`
- [ ] 4.3 Add ERT test for `mtp-tramp-handle-delete-file` on existing file: mock backend and cache, verify backend called with correct object ID and cache refreshed
- [ ] 4.4 Add ERT test for `mtp-tramp-handle-delete-file` on nonexistent file: verify signals `file-error`
- [ ] 4.5 Add ERT test for `mtp-tramp-handle-delete-directory` on empty directory without recursive flag: verify backend called and cache refreshed
- [ ] 4.6 Add ERT test for `mtp-tramp-handle-delete-directory` on non-empty directory without recursive flag: verify signals `file-error` "Directory not empty"
- [ ] 4.7 Add ERT test for `mtp-tramp-handle-delete-directory` with recursive flag: verify all descendants deleted depth-first before directory itself, cache refreshed once

## 5. Validation

- [ ] 5.1 Run `make all` (compile + lint + test) and verify all pass
