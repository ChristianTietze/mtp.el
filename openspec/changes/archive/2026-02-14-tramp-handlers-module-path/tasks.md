## 1. Connection Lifecycle

- [x] 1.1 Update `mtp-tramp-maybe-open-connection` to branch on `mtp-backend-type`: module path does detect -> open -> storage-info -> store handle/storage-id/backend-type as connection properties, skip object tree/path index build; CLI path unchanged but stores `mtp-backend-type` = `cli`
- [x] 1.2 Update `mtp-tramp--refresh-cache` to check backend type: module path flushes `tramp-flush-directory-properties` only, CLI path unchanged
- [x] 1.3 Update `mtp-disconnect` in `mtp.el` to call `mtp-backend-close` with stored device handle when backend type is `module`, log "MTP [module]: released device handle"

## 2. Read-Only Handlers

- [x] 2.1 Update `mtp-tramp-handle-file-exists-p` to use `mtp-backend-resolve-path` when backend is `module`
- [x] 2.2 Update `mtp-tramp-handle-file-attributes` to use `mtp-backend-resolve-path` and `mtp-backend-list-dir` when backend is `module`
- [x] 2.3 Update `mtp-tramp-handle-directory-files-and-attributes` to use `mtp-backend-resolve-path` and `mtp-backend-list-dir` when backend is `module`
- [x] 2.4 Update `mtp-tramp-handle-file-name-all-completions` to use `mtp-backend-resolve-path` and `mtp-backend-list-dir` when backend is `module`
- [x] 2.5 Update `mtp-tramp-handle-file-system-info` to call `mtp-module-storage-info` for live storage query when backend is `module`

## 3. Write Handlers

- [x] 3.1 Update `mtp-tramp-handle-file-local-copy` to use `mtp-backend-resolve-path` and `mtp-backend-get-file` (with vec) when backend is `module`
- [x] 3.2 Update `mtp-tramp-handle-write-region` to use dispatch functions (with vec) when backend is `module`
- [x] 3.3 Update `mtp-tramp-handle-copy-file` to use dispatch functions (with vec) for all directions when backend is `module`
- [x] 3.4 Update `mtp-tramp-handle-delete-file` to use `mtp-backend-resolve-path` and `mtp-backend-delete-file` (with vec) when backend is `module`
- [x] 3.5 Update `mtp-tramp-handle-delete-directory` to use `mtp-backend-resolve-path`, recursive `mtp-backend-list-dir`, and `mtp-backend-delete-file` (with vec) when backend is `module`
- [x] 3.6 Update `mtp-tramp-handle-make-directory` to use `mtp-backend-resolve-path` and `mtp-backend-make-directory` (with vec) when backend is `module`
- [x] 3.7 Update `mtp-tramp-handle-rename-file` to use `mtp-backend-rename-file` (with vec and source-parent-id) when backend is `module`

## 4. Helper Functions

- [x] 4.1 Add `mtp-tramp--module-backend-p` helper to check `(eq 'module (tramp-get-connection-property vec "mtp-backend-type"))` for use in all handlers
- [x] 4.2 Add `mtp-tramp--module-resolve` helper to wrap `mtp-backend-resolve-path` with handle/storage-id extraction from connection properties
- [x] 4.3 Add `mtp-tramp--module-list-children` helper to wrap `mtp-backend-list-dir` with handle extraction, converting returned plists to the format expected by `mtp-tramp--object-to-attributes`
- [x] 4.4 Add `mtp-tramp--module-collect-descendants` for recursive depth-first listing via `mtp-backend-list-dir` (used by delete-directory)

## 5. Tests

- [ ] 5.1 Add ERT test for module connection open: mock `mtp-backend-detect`, `mtp-backend-open`, `mtp-module-storage-info`; verify connection properties are set correctly
- [ ] 5.2 Add ERT tests for module `file-exists-p`: mock `mtp-backend-resolve-path`; verify returns t for found, nil for not found
- [ ] 5.3 Add ERT tests for module `file-attributes`: mock resolve-path and list-dir; verify 11-element attribute list
- [ ] 5.4 Add ERT tests for module `directory-files-and-attributes`: mock list-dir; verify entry list with "." and ".."
- [ ] 5.5 Add ERT tests for module `file-name-all-completions`: mock list-dir; verify completion candidates
- [ ] 5.6 Add ERT tests for module `file-local-copy`: mock resolve-path and get-file; verify temp file returned
- [ ] 5.7 Add ERT tests for module `write-region`: mock resolve-path, delete-file, send-file; verify upload sequence
- [ ] 5.8 Add ERT tests for module `delete-file` and `delete-directory`: mock resolve-path, list-dir, delete-file; verify deletion calls
- [ ] 5.9 Add ERT tests for module `file-system-info`: mock `mtp-module-storage-info`; verify live query result
- [ ] 5.10 Add ERT test for module disconnect: mock `mtp-backend-close`; verify handle is released
- [ ] 5.11 Verify all existing CLI tests still pass with `make test`

## 6. Validation

- [ ] 6.1 Run `make all` (compile + lint + test) and ensure green
