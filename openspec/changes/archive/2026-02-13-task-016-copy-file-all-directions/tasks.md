## 1. Device-to-Local Copy

- [ ] 1.1 Add `(t1 (not t2))` branch to `mtp-tramp-handle-copy-file`: resolve source path to object ID, check already-exists on local destination, call `mtp-backend-get-file` with destination path
- [ ] 1.2 Add KEEP-DATE support: when non-nil, read source mtime from object-tree and call `set-file-times` on destination after download
- [ ] 1.3 Add source-not-found guard: signal `file-missing` when source path is not in path-index

## 2. Device-to-Device Copy

- [ ] 2.1 Add `(t1 t2)` branch to `mtp-tramp-handle-copy-file`: download source to temp via `mtp-backend-get-file`, upload temp to destination parent via `mtp-backend-send-file`, clean up temp in `unwind-protect`, refresh cache
- [ ] 2.2 Add already-exists check on the destination device's path-index before starting the temp download

## 3. Cleanup and Fallback

- [ ] 3.1 Add `(not t1) (not t2)` local-to-local fallback branch: delegate to `tramp-run-real-handler`
- [ ] 3.2 Remove `(ignore keep-date)` and update docstring to reflect all directions are now supported

## 4. Tests

- [ ] 4.1 Add ERT test for device-to-local copy (mock `mtp-backend-get-file`, verify called with correct object ID and destination path)
- [ ] 4.2 Add ERT test for device-to-local with KEEP-DATE (verify `set-file-times` called with source mtime)
- [ ] 4.3 Add ERT test for device-to-local source not found (verify `file-missing` signal)
- [ ] 4.4 Add ERT test for device-to-local destination already exists without ok-if-already-exists (verify `file-already-exists` signal)
- [ ] 4.5 Add ERT test for device-to-device copy (verify `mtp-backend-get-file` then `mtp-backend-send-file` called, temp file cleaned up, cache refreshed)
- [ ] 4.6 Add ERT test for device-to-device destination already exists (verify `file-already-exists` signal)

## 5. Validation

- [ ] 5.1 Run `make all` (compile + lint + test) and verify all pass
