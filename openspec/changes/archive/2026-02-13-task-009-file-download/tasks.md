## 1. Backend: mtp-backend-get-file

- [ ] 1.1 Add `mtp-backend-get-file` function to `mtp-backend.el` that calls `mtp-getfile` via `call-process` with object-id (converted to string) and local-path as arguments, using a separate stderr temp file to capture error output
- [ ] 1.2 On non-zero exit, signal `file-error` with stderr contents; on success, return local-path
- [ ] 1.3 Add ERT test for successful download (mock `call-process` returning 0)
- [ ] 1.4 Add ERT test for failed download (mock `call-process` returning non-zero with stderr output)

## 2. Tramp Handler: mtp-tramp-handle-file-local-copy

- [ ] 2.1 Replace stub `mtp-tramp-handle-file-local-copy` in `mtp-tramp.el` with implementation that calls `mtp-tramp-maybe-open-connection`, resolves path via `mtp-tramp-object-id`, and signals `file-missing` if path not found
- [ ] 2.2 Create temp file via `tramp-make-tramp-temp-file`, call `mtp-backend-get-file` with resolved object ID and temp path, return temp path
- [ ] 2.3 Add `tramp-message` call for progress reporting before download
- [ ] 2.4 Add `declare-function` for `mtp-getfile-program` in `mtp-tramp.el` if not already present

## 3. Tests: Tramp Handler

- [ ] 3.1 Add ERT test for successful `file-local-copy` with mocked connection and backend
- [ ] 3.2 Add ERT test for `file-local-copy` on nonexistent path signaling `file-missing`

## 4. Verification

- [ ] 4.1 Run `make all` (compile + lint + test) and confirm all pass
