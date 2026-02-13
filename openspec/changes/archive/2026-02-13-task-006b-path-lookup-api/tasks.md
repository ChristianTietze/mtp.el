## 1. Implement Lookup Functions

- [ ] 1.1 Implement `mtp-tramp-resolve-path` in `mtp-tramp.el`: accept path, object-tree, and path-index; look up object-id in path-index, then return object plist from object-tree (or nil)
- [ ] 1.2 Implement `mtp-tramp-object-id` in `mtp-tramp.el`: accept path and path-index; return integer object-id from path-index (or nil)
- [ ] 1.3 Implement `mtp-tramp-children` in `mtp-tramp.el`: accept directory path, object-tree, and path-index; for "/" return all objects with parent-id 0, otherwise resolve path to object-id and filter object-tree by matching parent-id

## 2. Add ERT Tests

- [ ] 2.1 Add test `mtp-test-resolve-path-existing-file`: build hash tables from fixture objects, resolve a nested file path, verify returned plist matches
- [ ] 2.2 Add test `mtp-test-resolve-path-existing-directory`: resolve a directory path, verify returned plist has correct name and type
- [ ] 2.3 Add test `mtp-test-resolve-path-nonexistent`: resolve a path not in the index, verify nil returned
- [ ] 2.4 Add test `mtp-test-children-of-root`: call children with "/" path, verify all root-level objects returned
- [ ] 2.5 Add test `mtp-test-children-of-subdirectory`: call children with a directory path, verify only direct children returned
- [ ] 2.6 Add test `mtp-test-children-of-empty-directory`: call children with a directory that has no children, verify nil returned

## 3. Validate

- [ ] 3.1 Run `make all` and verify compile + lint + test all pass
