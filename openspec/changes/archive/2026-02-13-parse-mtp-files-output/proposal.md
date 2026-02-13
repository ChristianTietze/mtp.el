## Why

The backend layer (`mtp-backend.el`) currently only parses `mtp-detect` output for device discovery. To populate the object tree cache that all Tramp read operations depend on, we need to parse `mtp-files` output into structured object plists. This is a prerequisite for building the path index (TASK-006a) and every file operation handler downstream.

## What Changes

- Add `mtp-backend-list-files` function to `mtp-backend.el` that calls `mtp-files` via `call-process` and parses the output into a flat list of MTP object plists
- Each object plist contains keys `:id`, `:name`, `:size`, `:type` (`file` or `dir`), `:parent-id`, `:storage-id`, `:mtime`
- Handle `Filetype: FOLDER` as `:type dir`, all others as `:type file`
- Handle absent modification date (DA-07) by using 0 as placeholder
- Add fixture file `test/fixtures/mtp-files-supernote.txt` with real device output
- Add ERT tests covering: normal listing, empty device, directory entries, files with spaces, zero-byte files

## Capabilities

### New Capabilities

- `mtp-files-parsing`: Parsing of `mtp-files` CLI output into structured MTP object plists for cache population

### Modified Capabilities

## Impact

- `mtp-backend.el`: new public function `mtp-backend-list-files`, new internal parsing functions
- `test/mtp-test.el`: new ERT tests for file listing parser
- `test/fixtures/`: new fixture files for mtp-files output scenarios
- Downstream: enables TASK-006a (object tree building) and all Tramp read handlers
