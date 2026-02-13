## Why

`mtp-backend.el` currently has no device detection capability. The first step in the MTP connection flow (SPEC Section 5.12) is calling `mtp-backend-detect` to discover connected devices, but this function does not exist yet. Without it, no Tramp connection can be established. TASK-003 implements the parser that converts raw `mtp-detect` CLI output into structured device plists that the rest of the package depends on.

## What Changes

- Add `mtp-backend-detect` function to `mtp-backend.el` that calls `mtp-detect` via `call-process`, captures stdout, and parses it into a list of device plists
- Each device plist contains keys: `:name`, `:model`, `:manufacturer`, `:serial`, `:bus`, `:devnum`, `:storage-id`, `:storage-total`, `:storage-free`
- Handle four cases: zero devices (empty list), single device, multiple devices, and malformed output (skip unparseable entries)
- Use `rx` for all regexp patterns
- Add test fixture files captured from real `mtp-detect` output: single Supernote device, no devices, multiple devices, malformed output
- Add ERT tests mocking `call-process` with fixture data for each case

## Capabilities

### New Capabilities

- `parse-mtp-detect`: Parsing of `mtp-detect` CLI output into structured device plists, including subprocess invocation, `rx`-based field extraction, multi-device splitting, and graceful handling of missing or malformed output

### Modified Capabilities

## Impact

- **mtp-backend.el**: Add `mtp-backend-detect` function and internal parsing helpers with `mtp--` prefix
- **test/mtp-test.el**: Add `mtp-test-parse-detect` test group with tests for single device, no devices, multiple devices, and malformed output
- **test/fixtures/**: Add `mtp-detect-supernote.txt`, `mtp-detect-none.txt`, `mtp-detect-multi.txt`, `mtp-detect-malformed.txt`
- **Downstream**: `mtp-tramp-maybe-open-connection` (TASK-006+) will call `mtp-backend-detect` as the first step in the connection flow
- **Reqs**: FR-001, INT-001
