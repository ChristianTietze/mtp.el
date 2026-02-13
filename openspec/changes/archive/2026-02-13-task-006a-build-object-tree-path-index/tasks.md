## 1. Build Object Tree

- [ ] 1.1 Implement `mtp-tramp-build-object-tree` in `mtp-tramp.el`: accept flat object list, return hash-table mapping object-id to object plist, sized to input length
- [ ] 1.2 Add ERT test: 14-object fixture list produces hash-table with 14 entries, each retrievable by ID
- [ ] 1.3 Add ERT test: empty object list produces empty hash-table

## 2. Build Path Index

- [ ] 2.1 Implement `mtp-tramp-build-path-index` in `mtp-tramp.el`: accept object-tree hash-table, return (path-index . root-objects) cons where path-index maps absolute path string to object-id and root-objects is list of root object-ids; use memoized parent-chain walking
- [ ] 2.2 Add ERT test: root-level objects (parent-id = 0) map to "/Name" paths
- [ ] 2.3 Add ERT test: one-level nested objects produce correct "/Parent/Child" paths
- [ ] 2.4 Add ERT test: deeply nested chain (12 levels) produces correct full path
- [ ] 2.5 Add ERT test: root-objects list contains exactly the objects with parent-id = 0
- [ ] 2.6 Add ERT test: empty object-tree produces empty path-index and nil root-objects

## 3. Edge Cases

- [ ] 3.1 Add ERT test: orphaned object (parent-id references nonexistent ID) is excluded from path-index but remains in object-tree
- [ ] 3.2 Add ERT test: objects from multiple storage-ids are all indexed in both hash-tables
- [ ] 3.3 Add ERT test: memoization handles 100-object single chain without error

## 4. Validate

- [ ] 4.1 Run `make all` (compile + lint + test) and verify all pass
