## 1. Verify Existing Tests Pass

- [x] 1.1 Run `make all` and confirm compile + lint + test all pass with zero failures
- [x] 1.2 Confirm the test count is at least 215 (the pre-TASK-033 count of existing tests)

## 2. Forced CLI Backend Handler Tests

For each handler modified in TASK-031, add a test that forces `mtp-backend-type` to `cli`, mocks the CLI cache structures (object-tree, path-index), and verifies the CLI code path is exercised (not the module path).

- [x] 2.1 Add `mtp-test-forced-cli-file-attributes`: force `cli`, call `mtp-tramp-handle-file-attributes`, verify path-index/object-tree used, `mtp-backend-resolve-path` NOT called
- [x] 2.2 Add `mtp-test-forced-cli-file-exists-p`: force `cli`, call `mtp-tramp-handle-file-exists-p`, verify path-index used
- [x] 2.3 Add `mtp-test-forced-cli-directory-files-and-attributes`: force `cli`, call handler, verify object-tree children used, `mtp-backend-list-dir` NOT called
- [x] 2.4 Add `mtp-test-forced-cli-file-name-all-completions`: force `cli`, call handler, verify object-tree used
- [x] 2.5 Add `mtp-test-forced-cli-file-local-copy`: force `cli`, call handler, verify `mtp-backend-get-file` called with `mtp-getfile-program`
- [x] 2.6 Add `mtp-test-forced-cli-write-region`: force `cli`, call handler, verify `mtp-backend-send-file` called with `mtp-sendfile-program`
- [x] 2.7 Add `mtp-test-forced-cli-delete-file`: force `cli`, call handler, verify `mtp-backend-delete-file` called with `mtp-delfile-program`
- [x] 2.8 Add `mtp-test-forced-cli-delete-directory`: force `cli`, call handler on empty directory, verify `mtp-backend-delete-file` called with `mtp-delfile-program`
- [x] 2.9 Add `mtp-test-forced-cli-make-directory`: force `cli`, call handler, verify `mtp-backend-make-directory` called with `mtp-newfolder-program`
- [x] 2.10 Add `mtp-test-forced-cli-rename-file`: force `cli`, call handler for same-device rename, verify `mtp-backend-rename-file` called with program arguments
- [x] 2.11 Add `mtp-test-forced-cli-file-system-info`: force `cli`, call handler, verify device plist used, `mtp-module-storage-info` NOT called
- [x] 2.12 Add `mtp-test-forced-cli-copy-file`: force `cli`, call handler for local-to-device, verify `mtp-backend-send-file` called with `mtp-sendfile-program`

## 3. Forced Module Backend Handler Tests

For each handler modified in TASK-031, add a test that forces `mtp-backend-type` to `module`, mocks module functions, and verifies the module code path is exercised.

- [x] 3.1 Add `mtp-test-forced-module-file-attributes`: force `module`, call handler, verify `mtp-backend-resolve-path` and `mtp-backend-list-dir` called
- [x] 3.2 Add `mtp-test-forced-module-file-exists-p`: force `module`, call handler, verify `mtp-backend-resolve-path` called
- [x] 3.3 Add `mtp-test-forced-module-directory-files-and-attributes`: force `module`, call handler, verify `mtp-backend-list-dir` called
- [x] 3.4 Add `mtp-test-forced-module-file-name-all-completions`: force `module`, call handler, verify `mtp-backend-list-dir` called
- [x] 3.5 Add `mtp-test-forced-module-file-local-copy`: force `module`, call handler, verify `mtp-backend-resolve-path` called, `mtp-backend-get-file` called with vec
- [x] 3.6 Add `mtp-test-forced-module-write-region`: force `module`, call handler, verify `mtp-backend-resolve-path` called, `mtp-backend-send-file` called with vec
- [x] 3.7 Add `mtp-test-forced-module-delete-file`: force `module`, call handler, verify `mtp-backend-resolve-path` called, `mtp-backend-delete-file` called with vec
- [x] 3.8 Add `mtp-test-forced-module-delete-directory`: force `module`, call handler, verify `mtp-backend-resolve-path` called
- [x] 3.9 Add `mtp-test-forced-module-make-directory`: force `module`, call handler, verify `mtp-backend-resolve-path` called, `mtp-backend-make-directory` called with vec
- [x] 3.10 Add `mtp-test-forced-module-rename-file`: force `module`, call handler, verify `mtp-backend-resolve-path` called, `mtp-backend-rename-file` called with vec
- [x] 3.11 Add `mtp-test-forced-module-file-system-info`: force `module`, call handler, verify `mtp-module-storage-info` called
- [x] 3.12 Add `mtp-test-forced-module-copy-file`: force `module`, call handler for local-to-device, verify `mtp-backend-resolve-path` called

## 4. Forced Backend Connection & Disconnect Tests

- [x] 4.1 Add `mtp-test-forced-cli-maybe-open-connection`: force `cli`, verify `mtp-backend-list-folders` and `mtp-backend-list-files` called, object-tree and path-index built, `"mtp-backend-type"` stored as `cli`
- [x] 4.2 Add `mtp-test-forced-module-maybe-open-connection`: force `module`, verify `mtp-backend-open` called, `mtp-module-storage-info` called, handle stored, `"mtp-backend-type"` stored as `module`, `mtp-backend-list-files` NOT called
- [x] 4.3 Add `mtp-test-forced-cli-disconnect`: force `cli`, verify `mtp-backend-close` NOT called
- [x] 4.4 Add `mtp-test-forced-module-disconnect`: force `module`, verify `mtp-backend-close` called with handle

## 5. Backend Dispatch Routing Tests

- [x] 5.1 Add `mtp-test-dispatch-get-file-cli`: force `cli`, call `mtp-backend-get-file`, verify `mtp-backend-get-file-cli` called
- [x] 5.2 Add `mtp-test-dispatch-send-file-cli`: force `cli`, call `mtp-backend-send-file`, verify `mtp-backend-send-file-cli` called
- [x] 5.3 Add `mtp-test-dispatch-delete-file-cli`: force `cli`, call `mtp-backend-delete-file`, verify `mtp-backend-delete-file-cli` called
- [x] 5.4 Add `mtp-test-dispatch-make-directory-cli`: force `cli`, call `mtp-backend-make-directory`, verify `mtp-backend-make-directory-cli` called
- [x] 5.5 Add `mtp-test-dispatch-rename-file-cli`: force `cli`, call `mtp-backend-rename-file`, verify `mtp-backend-rename-file-cli` called

## 6. Final Validation

- [x] 6.1 Run `make all` and verify compile + lint + test all pass
- [x] 6.2 Verify total test count is at least 215 + number of new tests added
- [x] 6.3 Verify no existing test name was removed from `test/mtp-test.el`
