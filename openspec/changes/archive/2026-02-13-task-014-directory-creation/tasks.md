## 1. Backend Make Directory Function

- [ ] 1.1 Implement `mtp-backend-make-directory` in `mtp-backend.el` using `call-process` + stderr temp file pattern; accepts `(program name parent-id storage-id)`, calls `mtp-newfolder` with name, parent-id as string, storage-id as string, returns `t` on success, signals `file-error` with stderr on non-zero exit
- [ ] 1.2 Add `declare-function` for `mtp-newfolder-program` in `mtp-tramp.el` if not already present

## 2. Tramp make-directory Handler

- [ ] 2.1 Implement `mtp-tramp-handle-make-directory` in `mtp-tramp.el` (without PARENTS): parse file name, open connection, check if path already exists (signal `file-already-exists`), resolve parent path to object ID and storage ID (root uses parent-id 0 and device storage-id), signal `file-error` if parent not found, call `mtp-backend-make-directory` with `mtp-newfolder-program`, directory name, parent-id, and storage-id, then call `mtp-tramp--refresh-cache`
- [ ] 2.2 Implement PARENTS support in `mtp-tramp-handle-make-directory`: when PARENTS is non-nil, split target path into components, walk from root creating each missing intermediate directory via backend with cache refresh after each creation; skip existing directory components; signal `file-error` if a path component exists as a file (not directory); succeed silently if target already exists as directory

## 3. Tests

- [ ] 3.1 Add ERT test for `mtp-backend-make-directory` success case: mock `call-process` to return 0, verify returns `t` and args passed correctly (name, parent-id string, storage-id string)
- [ ] 3.2 Add ERT test for `mtp-backend-make-directory` error case: mock `call-process` to return non-zero, verify signals `file-error`
- [ ] 3.3 Add ERT test for `mtp-tramp-handle-make-directory` at root: mock backend and cache, verify backend called with parent-id 0, device storage-id, and cache refreshed
- [ ] 3.4 Add ERT test for `mtp-tramp-handle-make-directory` inside subdirectory: verify parent resolved to correct object ID and storage ID
- [ ] 3.5 Add ERT test for `mtp-tramp-handle-make-directory` when parent missing without PARENTS: verify signals `file-error`
- [ ] 3.6 Add ERT test for `mtp-tramp-handle-make-directory` when name already exists: verify signals `file-already-exists`
- [ ] 3.7 Add ERT test for `mtp-tramp-handle-make-directory` with PARENTS creating nested directories: verify backend called for each missing component with correct parent-ids, cache refreshed after each
- [ ] 3.8 Add ERT test for `mtp-tramp-handle-make-directory` with PARENTS when target already exists: verify succeeds silently

## 4. Validation

- [ ] 4.1 Run `make all` (compile + lint + test) and verify all pass
