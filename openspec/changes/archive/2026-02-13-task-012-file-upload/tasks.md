## 1. Backend: mtp-backend-send-file

- [ ] 1.1 Add `mtp-backend-send-file` function to `mtp-backend.el` that calls `mtp-sendfile` via `call-process` with local-path, parent-id (as string), and storage-id (as string) as positional arguments, using a separate stderr temp file to capture error output
- [ ] 1.2 On non-zero exit, signal `file-error` with stderr contents; on success, return `t`
- [ ] 1.3 Add ERT test for successful upload (mock `call-process` returning 0, verify args passed)
- [ ] 1.4 Add ERT test for failed upload (mock `call-process` returning non-zero with stderr output)

## 2. Tramp Handler: mtp-tramp-handle-write-region

- [ ] 2.1 Replace stub `mtp-tramp-handle-write-region` in `mtp-tramp.el` with implementation that calls `mtp-tramp-maybe-open-connection`, writes region to temp file, resolves parent directory path to object ID and storage ID from cached path index
- [ ] 2.2 For root parent (`/`), use parent-id 0 and device storage ID from connection property; for non-root, use parent object's `:id` and `:storage-id`
- [ ] 2.3 Call `mtp-backend-send-file` with temp file path, parent ID, and storage ID, then delete temp file
- [ ] 2.4 After successful upload, flush Tramp file properties for parent directory, re-run `mtp-backend-list-files`, rebuild object tree and path index, store as connection properties
- [ ] 2.5 Handle VISIT argument: when VISIT is t or a string, call `set-visited-file-modtime` and set `set-buffer-modified-p` to nil
- [ ] 2.6 Add `declare-function` for `mtp-sendfile-program` in `mtp-tramp.el` if not already present

## 3. Tramp Handler: mtp-tramp-handle-copy-file (local-to-device)

- [ ] 3.1 Replace stub `mtp-tramp-handle-copy-file` in `mtp-tramp.el` with implementation that detects local-to-device direction (source is not a Tramp remote path, destination is MTP)
- [ ] 3.2 Check `ok-if-already-exists`: if nil and destination exists in cache, signal `file-already-exists`
- [ ] 3.3 Resolve destination parent directory, call `mtp-backend-send-file` with local source path, parent ID, and storage ID
- [ ] 3.4 Invalidate and rebuild cache using the same sequence as write-region (extract shared cache-rebuild helper)

## 4. Tests

- [ ] 4.1 Add ERT test for successful `write-region` to `/mtp::/Document/new.txt` with mocked connection and backend, verifying sendfile is called with correct parent ID and storage ID
- [ ] 4.2 Add ERT test for `write-region` to root directory (`/mtp::/newfile.txt`) verifying parent-id 0 and device storage ID
- [ ] 4.3 Add ERT test for cache rebuild after `write-region` (verify `mtp-backend-list-files` is called and connection properties are updated)
- [ ] 4.4 Add ERT test for `copy-file` from local to MTP path with mocked backend
- [ ] 4.5 Add ERT test for `copy-file` signaling `file-already-exists` when destination exists and ok-if-already-exists is nil

## 5. Verification

- [ ] 5.1 Run `make all` (compile + lint + test) and confirm all pass
