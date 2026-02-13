## 1. Test Cases

- [ ] 1.1 Add test for directory entry overwritten by file entry preserves dir type
- [ ] 1.2 Add test for directory entry overwritten by directory entry remains dir
- [ ] 1.3 Add test for file entry overwritten by directory entry becomes dir
- [ ] 1.4 Add test for file entry overwritten by file entry remains file
- [ ] 1.5 Add test for non-duplicate entries remain unaffected

## 2. Implementation

- [ ] 2.1 Add defensive merge logic to mtp-tramp-build-object-tree
- [ ] 2.2 Add ordering contract comment in mtp-tramp-maybe-open-connection
- [ ] 2.3 Add ordering contract comment in mtp-tramp--refresh-cache

## 3. Validation

- [ ] 3.1 Run make all to verify compile + lint + test pass
- [ ] 3.2 Verify all new tests pass
