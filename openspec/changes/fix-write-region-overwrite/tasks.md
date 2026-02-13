## 1. Test Infrastructure

- [ ] 1.1 Add test for write-region overwriting existing file
- [ ] 1.2 Add test for copy-file local-to-device overwrite with ok-if-already-exists
- [ ] 1.3 Add test for copy-file device-to-device overwrite with ok-if-already-exists

## 2. write-region Handler

- [ ] 2.1 Add existence check for destination path in path-index before upload
- [ ] 2.2 Call mtp-backend-delete-file with existing object ID when path exists
- [ ] 2.3 Verify write-region tests pass

## 3. copy-file Handler - Local-to-Device

- [ ] 3.1 Add existence check for destination path after ok-if-already-exists validation
- [ ] 3.2 Call mtp-backend-delete-file with existing object ID when ok-if-already-exists is non-nil
- [ ] 3.3 Verify local-to-device copy tests pass

## 4. copy-file Handler - Device-to-Device

- [ ] 4.1 Add existence check for destination path after ok-if-already-exists validation
- [ ] 4.2 Call mtp-backend-delete-file with existing object ID when ok-if-already-exists is non-nil
- [ ] 4.3 Verify device-to-device copy tests pass

## 5. Validation

- [ ] 5.1 Run make all to verify compile, lint, and all tests pass
- [ ] 5.2 Commit the change
