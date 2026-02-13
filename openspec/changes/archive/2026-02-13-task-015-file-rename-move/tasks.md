## 1. Backend Implementation

- [ ] 1.1 Implement `mtp-backend-rename-file` in `mtp-backend.el`: download source to temp via `mtp-backend-get-file`, rename temp file to NEW-NAME, upload via `mtp-backend-send-file` to dest parent, delete source via `mtp-backend-delete-file`, clean up temp file in `unwind-protect`
- [ ] 1.2 Add ERT test for backend same-directory rename (mock all three CLI calls, verify call sequence and args)
- [ ] 1.3 Add ERT test for backend cross-directory move (different dest parent ID)
- [ ] 1.4 Add ERT test for backend temp file cleanup on upload failure (verify temp deleted, source NOT deleted, error propagated)

## 2. Tramp Handler Implementation

- [ ] 2.1 Replace stub `mtp-tramp-handle-rename-file` with full implementation: resolve source path to object, check destination exists/ok-if-already-exists, resolve dest parent to ID and storage ID, extract new filename, call backend rename, rebuild cache
- [ ] 2.2 Add directory rename guard: signal `file-error` when source resolves to a directory object
- [ ] 2.3 Add cross-device rename support: detect when one side is MTP and the other is local, delegate to `copy-file` + `delete-file`

## 3. Tramp Handler Tests

- [ ] 3.1 Add ERT test for same-directory rename via Tramp handler (verify backend called with correct IDs, cache refreshed)
- [ ] 3.2 Add ERT test for cross-directory move via Tramp handler (different parent directory)
- [ ] 3.3 Add ERT test for source file not found (verify `file-missing` signal)
- [ ] 3.4 Add ERT test for destination parent not found (verify `file-error` signal)
- [ ] 3.5 Add ERT test for destination already exists without ok-if-already-exists (verify `file-already-exists` signal)
- [ ] 3.6 Add ERT test for destination parent is root (verify parent-id 0 and device storage-id used)
- [ ] 3.7 Add ERT test for directory rename attempt (verify `file-error` signal)
- [ ] 3.8 Add ERT test for cross-device MTP-to-local rename (verify copy-file + delete-file delegation)
- [ ] 3.9 Add ERT test for cross-device local-to-MTP rename (verify copy-file + delete-file delegation)

## 4. Validation

- [ ] 4.1 Run `make all` (compile + lint + test) and verify all pass
