## 1. Helper Functions

- [ ] 1.1 Implement `mtp-tramp--get-cache` helper that calls `mtp-tramp-maybe-open-connection` on the Tramp vector and returns `(object-tree . path-index)` from connection properties
- [ ] 1.2 Implement `mtp-tramp--normalize-localname` helper that strips trailing slashes (except bare "/") from localname for path-index lookup
- [ ] 1.3 Implement `mtp-tramp--make-attributes` helper that takes an object plist (or nil for root) and returns the 11-element file-attributes list per SPEC Section 5.10

## 2. Simple Predicate Handlers

- [ ] 2.1 Implement `mtp-tramp-handle-file-writable-p` to return t unconditionally (replace stub)
- [ ] 2.2 Implement `mtp-tramp-handle-file-executable-p` to return nil unconditionally (replace stub)
- [ ] 2.3 Add ERT tests for file-writable-p and file-executable-p

## 3. Cache-Reading Handlers

- [ ] 3.1 Implement `mtp-tramp-handle-file-exists-p` using path-index lookup with root "/" special case (replace stub)
- [ ] 3.2 Implement `mtp-tramp-handle-file-readable-p` delegating to `mtp-tramp-handle-file-exists-p` (replace stub)
- [ ] 3.3 Add ERT tests for file-exists-p (existing file, existing dir, root, nonexistent)
- [ ] 3.4 Add ERT tests for file-readable-p (existing, nonexistent)

## 4. File Attributes Handler

- [ ] 4.1 Implement `mtp-tramp-handle-file-attributes` using path-index lookup, root "/" synthetic entry, and `mtp-tramp--make-attributes` (replace stub)
- [ ] 4.2 Add ERT tests for file-attributes: regular file, directory, root path, nonexistent path, 11-element list shape validation

## 5. Directory Listing Handler

- [ ] 5.1 Implement `mtp-tramp-handle-directory-files-and-attributes` with "." / ".." entries, MATCH regexp filtering, NOSORT, FULL path expansion, and COUNT truncation (replace stub)
- [ ] 5.2 Add ERT tests for directory-files-and-attributes: root listing with dot entries, subdirectory listing, MATCH filtering, NOSORT behavior, FULL parameter, COUNT parameter, empty directory

## 6. Verification

- [ ] 6.1 Run `make all` and verify compile + lint + test pass
