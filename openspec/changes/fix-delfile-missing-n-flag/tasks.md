## 1. Test Updates

- [ ] 1.1 Update delete-file test mock to expect `-n` flag before object-id
- [ ] 1.2 Update delete-directory test mocks to expect `-n` flag before object-id
- [ ] 1.3 Update any rename-file test mocks that verify delete step to expect `-n` flag

## 2. Production Code Fix

- [ ] 2.1 Add `-n` flag to call-process invocation in mtp-backend-delete-file

## 3. Verification

- [ ] 3.1 Run `make all` to verify tests pass
- [ ] 3.2 Verify byte-compilation succeeds
- [ ] 3.3 Verify lint passes
