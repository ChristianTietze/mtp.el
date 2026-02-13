## 1. Fixture Data

- [ ] 1.1 Create `test/fixtures/mtp-detect-supernote.txt` with realistic single Supernote A5 X device output including libmtp preamble, USB device info, Manufacturer/Model/Serial fields, and Storage ID/MaxCapacity/FreeSpaceInBytes section
- [ ] 1.2 Create `test/fixtures/mtp-detect-none.txt` with libmtp preamble and no device blocks (no raw devices found)
- [ ] 1.3 Create `test/fixtures/mtp-detect-multi.txt` with two device blocks: Supernote A5 X and a second device (e.g., Android phone)
- [ ] 1.4 Create `test/fixtures/mtp-detect-malformed.txt` with one truncated device block (missing Serial number) followed by one valid device block

## 2. Tests (TDD -- write failing tests first)

- [ ] 2.1 Add helper function `mtp-test-fixture-path` that resolves fixture file paths relative to the test directory
- [ ] 2.2 Add helper function `mtp-test-read-fixture` that reads a fixture file into a string
- [ ] 2.3 Add ERT test `mtp-test-parse-detect-single-device` that mocks `call-process` with Supernote fixture data and verifies `mtp-backend-detect` returns a single-element list with correct `:manufacturer`, `:model`, `:name`, `:serial`, `:storage-id`, `:storage-total`, `:storage-free` values
- [ ] 2.4 Add ERT test `mtp-test-parse-detect-no-devices` that mocks `call-process` with no-devices fixture data and verifies `mtp-backend-detect` returns `nil`
- [ ] 2.5 Add ERT test `mtp-test-parse-detect-multiple-devices` that mocks `call-process` with multi-device fixture data and verifies `mtp-backend-detect` returns a two-element list with correct fields for each device
- [ ] 2.6 Add ERT test `mtp-test-parse-detect-malformed` that mocks `call-process` with malformed fixture data and verifies `mtp-backend-detect` returns only the valid device, skipping the malformed entry
- [ ] 2.7 Add ERT test `mtp-test-parse-detect-error-exit` that mocks `call-process` to return non-zero exit code and verifies `mtp-backend-detect` signals `file-error`
- [ ] 2.8 Add ERT test `mtp-test-parse-detect-name-derivation` that verifies `:name` is derived from `:model` with spaces replaced by underscores

## 3. Implementation

- [ ] 3.1 Define internal `rx` patterns in `mtp-backend.el` for matching Manufacturer, Model, Serial number, Storage ID, MaxCapacity, FreeSpaceInBytes, and USB bus/device lines
- [ ] 3.2 Implement `mtp--parse-detect-device` internal function that takes a device block string and returns a device plist or nil if required fields are missing
- [ ] 3.3 Implement `mtp--split-detect-blocks` internal function that splits full `mtp-detect` output into individual device block strings
- [ ] 3.4 Implement `mtp-backend-detect` that accepts a program path, calls it via `call-process`, checks exit code, splits output into blocks, parses each block, filters nil results, and returns the list of device plists

## 4. Verification

- [ ] 4.1 Run `make all` and confirm compile, lint, and test all pass
