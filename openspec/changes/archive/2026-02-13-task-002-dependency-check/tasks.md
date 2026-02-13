## 1. Tests (TDD -- write failing tests first)

- [ ] 1.1 Add ERT test `mtp-test-check-deps-missing` that mocks `executable-find` to return nil and verifies `mtp-backend-check-dependencies` signals an error matching the expected message format
- [ ] 1.2 Add ERT test `mtp-test-check-deps-missing-custom-program` that sets a custom program name, mocks `executable-find` to return nil, and verifies the error message includes the custom program name
- [ ] 1.3 Add ERT test `mtp-test-check-deps-present` that mocks `executable-find` to return a path string and verifies `mtp-backend-check-dependencies` returns without error

## 2. Implementation

- [ ] 2.1 Define `mtp-backend-check-dependencies` in `mtp-backend.el` that accepts a program name string, calls `executable-find`, and signals `error` with the formatted message when not found
- [ ] 2.2 Add call to `mtp-backend-check-dependencies` in `mtp.el` with `mtp-detect-program` as the argument, placed after the defcustom definition and before `(provide 'mtp)`

## 3. Verification

- [ ] 3.1 Run `make all` and confirm compile, lint, and test all pass
