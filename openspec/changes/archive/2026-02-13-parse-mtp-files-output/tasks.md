## 1. Fixture Data

- [ ] 1.1 Create test/fixtures/mtp-files-supernote.txt with real Supernote mtp-files output containing directories, files with spaces, and zero-byte files
- [ ] 1.2 Create test/fixtures/mtp-files-empty.txt with mtp-files output for a device with no files
- [ ] 1.3 Create test/fixtures/mtp-files-malformed.txt with mtp-files output containing one valid and one malformed entry

## 2. Failing Tests (TDD Red Phase)

- [ ] 2.1 Add ERT test mtp-test-parse-files-single-device that mocks call-process with supernote fixture, calls mtp-backend-list-files, asserts object count and field values
- [ ] 2.2 Add ERT test mtp-test-parse-files-empty-device that mocks call-process with empty fixture, asserts nil return
- [ ] 2.3 Add ERT test mtp-test-parse-files-directory-entries that asserts entries with Filetype: FOLDER have :type dir
- [ ] 2.4 Add ERT test mtp-test-parse-files-spaces-in-name that asserts filenames with spaces are preserved
- [ ] 2.5 Add ERT test mtp-test-parse-files-zero-byte that asserts zero-byte files have :size 0
- [ ] 2.6 Add ERT test mtp-test-parse-files-mtime-absent that asserts :mtime is 0 when no date field present
- [ ] 2.7 Add ERT test mtp-test-parse-files-storage-id-hex that asserts Storage ID 0x00010001 is parsed as integer 65537
- [ ] 2.8 Add ERT test mtp-test-parse-files-error-exit that asserts file-error is signaled on non-zero exit
- [ ] 2.9 Add ERT test mtp-test-parse-files-malformed-skipped that asserts malformed entries are skipped without error

## 3. Implementation (TDD Green Phase)

- [ ] 3.1 Implement mtp--split-files-blocks in mtp-backend.el to split mtp-files output on blank lines into per-object block strings
- [ ] 3.2 Implement mtp--parse-files-object in mtp-backend.el to parse a single block into an object plist with :id, :name, :size, :type, :parent-id, :storage-id, :mtime
- [ ] 3.3 Implement mtp-backend-list-files in mtp-backend.el as the public API function that calls the program via call-process and returns the parsed object list

## 4. Verification

- [ ] 4.1 Run make all and confirm compile + lint + test all pass
