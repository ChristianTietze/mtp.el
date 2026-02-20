## 1. Cache Infrastructure

- [x] 1.1 Add `mtp-tramp--module-list-all-objects` that recursively walks directories via `mtp-module-list-dir` from root and returns a flat object plist list
- [x] 1.2 Add ERT tests for `mtp-tramp--module-list-all-objects` with mocked `mtp-module-list-dir`

## 2. Connection Open

- [x] 2.1 Module path in `mtp-tramp-maybe-open-connection` calls `mtp-tramp--module-list-all-objects`, builds object-tree and path-index via existing functions, stores as connection properties
- [x] 2.2 Add ERT test verifying module connect sets `mtp-object-tree`, `mtp-path-index`, and `mtp-root-objects`

## 3. Read Handlers Switch to Cache

- [x] 3.1 `mtp-tramp--module-resolve` returns `(gethash path path-index)` instead of calling `mtp-backend-resolve-path`
- [x] 3.2 `mtp-tramp--module-list-children` returns `(mtp-tramp-children object-tree path-index path)` instead of calling `mtp-backend-list-dir`
- [x] 3.3 `mtp-tramp-handle-file-attributes` module path uses cache lookups via `mtp-tramp-resolve-path` (same as CLI path)
- [x] 3.4 `mtp-tramp-handle-file-exists-p` module path uses `(gethash path path-index)` (same as CLI path)
- [x] 3.5 `mtp-tramp-handle-directory-files-and-attributes` module path uses `mtp-tramp-children` (same as CLI path)
- [x] 3.6 `mtp-tramp-handle-file-name-all-completions` module path uses `mtp-tramp-children` (same as CLI path)
- [x] 3.7 `mtp-tramp-handle-file-local-copy` module path uses cache for object-id lookup
- [x] 3.8 Add ERT tests verifying read handlers use cache (no `mtp-backend-resolve-path` / `mtp-backend-list-dir` calls)

## 4. Cache Refresh

- [x] 4.1 `mtp-tramp--refresh-cache` module path calls `mtp-tramp--module-list-all-objects` and rebuilds object-tree/path-index/root-objects, then flushes Tramp file properties
- [x] 4.2 Add ERT test verifying module refresh-cache rebuilds cache properties

## 5. Write Handlers Use Cache + Rebuild

- [x] 5.1 Module write handlers (`write-region`, `delete-file`, `delete-directory`, `make-directory`, `rename-file`, `copy-file`) use cache for pre-mutation lookups and call `mtp-tramp--refresh-cache` after mutation
- [x] 5.2 Add ERT tests verifying write handlers trigger cache rebuild

## 6. Validation

- [x] 6.1 `make all` passes (compile + lint + test)
