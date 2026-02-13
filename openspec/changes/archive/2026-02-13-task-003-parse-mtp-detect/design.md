## Context

`mtp-backend.el` currently contains only `mtp-backend-check-dependencies`. The next step is implementing `mtp-backend-detect`, which calls `mtp-detect` via `call-process` and parses stdout into structured device plists. This is the first backend function and establishes the pattern for all subsequent CLI parsers (`mtp-backend-list-files`, etc.).

The `mtp-detect` CLI tool outputs verbose device information. Each device block contains `Manufacturer:`, `Model:`, `Serial number:` lines at the top level, and indented `Storage ID:`, `MaxCapacity:`, `FreeSpaceInBytes:` lines under a storage section. Multiple devices are separated by `Device N` markers. When no device is connected, the output contains a libmtp header but no device blocks.

The `mtp-detect-program` defcustom is defined in `mtp.el`. Since `mtp-backend.el` loads before `mtp.el` in the require chain, the detect function must accept the program path as an argument (same pattern as `mtp-backend-check-dependencies`).

## Goals / Non-Goals

**Goals:**

- Implement `mtp-backend-detect` that returns a list of device plists matching the shape in SPEC Section 4.1
- Parse all nine fields: `:name`, `:model`, `:manufacturer`, `:serial`, `:bus`, `:devnum`, `:storage-id`, `:storage-total`, `:storage-free`
- Handle zero, one, and multiple devices
- Skip malformed entries gracefully (no error, just omit from results)
- Use `rx` for all regexp construction per coding conventions
- Create realistic fixture data for test coverage
- TDD: write failing tests first, then implement

**Non-Goals:**

- Parsing the full mtp-detect output (supported operations, device capabilities, etc.) -- only the fields needed for the device plist
- Handling multiple storage areas per device (take the first storage block)
- Runtime caching of detect results (caching is handled at the Tramp layer)
- Parsing bus/devnum from mtp-detect output (these come from USB topology lines that may not be reliably present; use 0 as defaults)

## Decisions

**D1: Function signature -- accept program path as argument**

Same pattern as `mtp-backend-check-dependencies`. The function signature is `(mtp-backend-detect program)` where `program` is the path to `mtp-detect`. Called from `mtp.el` or `mtp-tramp.el` as `(mtp-backend-detect mtp-detect-program)`.

Alternative: read a dynamic variable directly. Rejected because `mtp-detect-program` is not bound when `mtp-backend.el` loads, and explicit arguments are clearer.

**D2: Parsing strategy -- split into device blocks, then extract fields per block**

The output from `mtp-detect` contains a preamble (libmtp version, USB device list) followed by device blocks. The approach:

1. Call `mtp-detect` via `call-process` into a temp buffer
2. Find device sections by searching for the USB device detection pattern (lines like `USB low-level info:` or the `Manufacturer:` field that starts each device block)
3. For each device section, extract fields using `rx`-based regexps: `Manufacturer: <value>`, `Model: <value>`, `Serial number: <value>`, `Storage ID: 0x<hex>`, `MaxCapacity: <number>`, `FreeSpaceInBytes: <number>`
4. Derive `:name` from model by replacing spaces with underscores
5. Return list of plists; skip any block missing required fields (manufacturer, model, serial)

Alternative: line-by-line state machine. Rejected as more complex; block splitting is simpler and matches the visual structure of the output.

**D3: `:name` derivation -- model with spaces replaced by underscores**

The `:name` field is used in Tramp paths (`/mtp:NAME:/path`). Tramp host names cannot contain spaces. Derive from `:model` by replacing spaces with underscores: `"Supernote A5 X"` becomes `"Supernote_A5_X"`. This matches the example in SPEC Section 4.1.

**D4: Storage ID parsing -- read hex string, convert to integer**

`mtp-detect` outputs `Storage ID: 0x00010001`. Parse the hex string and convert with `string-to-number` base 16. Store as an integer in the plist. This matches `#x00010001` shown in SPEC Section 4.1.

**D5: Bus and devnum -- extract from USB device line if present, default to 0**

The `mtp-detect` output includes USB bus/device info in a line like `bus: 20, dev: 4` or similar. Extract these when present; use 0 as default if the line format is not found. These fields are informational, not critical for operation.

**D6: Test fixtures -- realistic synthetic data based on SPEC Section 4.2 format**

Create fixture files:
- `mtp-detect-supernote.txt`: Realistic single Supernote A5 X device output with libmtp preamble, device info, and storage section
- `mtp-detect-none.txt`: libmtp preamble with "No raw devices found" or empty device list
- `mtp-detect-multi.txt`: Two device blocks (Supernote + Android phone)
- `mtp-detect-malformed.txt`: One valid device block followed by a truncated/malformed block

**D7: Error handling -- non-zero exit code signals file-error**

If `call-process` returns non-zero, signal `file-error` with the stderr output. If exit code is 0 but no devices are parseable, return an empty list (not an error -- zero devices is a valid state).

## Risks / Trade-offs

**[Risk] Real mtp-detect output format may differ from SPEC examples** -> The SPEC Section 4.2 shows a simplified excerpt. Real output includes much more (USB descriptors, supported operations, property lists). Mitigation: fixture data is created to be realistic; integration tests with a real device (TASK make test-integ) will catch format mismatches. The parser only searches for specific field patterns, ignoring unrecognized lines.

**[Risk] Multiple storage areas per device** -> Some devices expose multiple storages (internal + SD card). The parser takes the first storage block. Mitigation: document this limitation; a future enhancement can return a list of storage plists per device.

**[Trade-off] Synthetic fixtures vs. real captures** -> Ideally, fixtures come from `mtp-detect > file.txt` on a real device. Since we may not have a device connected during development, synthetic fixtures based on the documented format are used. The `make test-integ` target validates against real output.
