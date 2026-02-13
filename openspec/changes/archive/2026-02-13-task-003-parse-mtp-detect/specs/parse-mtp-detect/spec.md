## ADDED Requirements

### Requirement: mtp-backend-detect returns list of device plists from mtp-detect output
`mtp-backend-detect` SHALL accept a program path argument, invoke that program via `call-process`, parse stdout, and return a list of device plists. Each plist SHALL contain the keys `:name`, `:model`, `:manufacturer`, `:serial`, `:bus`, `:devnum`, `:storage-id`, `:storage-total`, `:storage-free`.

#### Scenario: Single Supernote device connected
- **WHEN** `mtp-detect` outputs a single device block with Manufacturer `Ratta`, Model `Supernote A5 X`, Serial `SNA5X0000000000`, Storage ID `0x00010001`, MaxCapacity `25769803776`, FreeSpaceInBytes `5590425600`
- **THEN** `mtp-backend-detect` returns a list containing one plist with `:manufacturer "Ratta"`, `:model "Supernote A5 X"`, `:name "Supernote_A5_X"`, `:serial "SNA5X0000000000"`, `:storage-id #x00010001`, `:storage-total 25769803776`, `:storage-free 5590425600`

#### Scenario: Multiple devices connected
- **WHEN** `mtp-detect` outputs two device blocks separated by device markers
- **THEN** `mtp-backend-detect` returns a list containing two plists, one per device, each with all required keys populated from their respective blocks

### Requirement: mtp-backend-detect returns empty list when no devices are connected
`mtp-backend-detect` SHALL return an empty list `nil` when `mtp-detect` reports no connected devices.

#### Scenario: No devices connected
- **WHEN** `mtp-detect` outputs its preamble but no device blocks (e.g., contains "No raw devices found")
- **THEN** `mtp-backend-detect` returns `nil`

### Requirement: mtp-backend-detect skips malformed device entries
`mtp-backend-detect` SHALL skip device blocks that are missing required fields (Manufacturer, Model, or Serial number) without signaling an error. Parseable devices in the same output SHALL still be returned.

#### Scenario: Malformed entry followed by valid entry
- **WHEN** `mtp-detect` output contains a truncated device block missing the Serial number field, followed by a complete valid device block
- **THEN** `mtp-backend-detect` returns a list containing only the valid device plist

#### Scenario: All entries malformed
- **WHEN** `mtp-detect` output contains only truncated or unparseable device blocks
- **THEN** `mtp-backend-detect` returns `nil`

### Requirement: mtp-backend-detect derives name from model
The `:name` field in the device plist SHALL be derived from `:model` by replacing all spaces with underscores. This value is used as the Tramp host identifier in `/mtp:NAME:/path` syntax.

#### Scenario: Model with spaces
- **WHEN** the parsed Model field is `"Supernote A5 X"`
- **THEN** the `:name` field in the returned plist is `"Supernote_A5_X"`

#### Scenario: Model without spaces
- **WHEN** the parsed Model field is `"Pixel7"`
- **THEN** the `:name` field in the returned plist is `"Pixel7"`

### Requirement: mtp-backend-detect parses storage values as integers
`:storage-id` SHALL be parsed from the hex string (e.g., `0x00010001`) and stored as an integer. `:storage-total` and `:storage-free` SHALL be parsed as integers from their decimal string representations.

#### Scenario: Hex storage ID
- **WHEN** the Storage ID line reads `Storage ID: 0x00010001`
- **THEN** `:storage-id` in the plist equals `65537` (which is `#x00010001`)

#### Scenario: Large capacity values
- **WHEN** MaxCapacity is `25769803776` and FreeSpaceInBytes is `5590425600`
- **THEN** `:storage-total` is `25769803776` and `:storage-free` is `5590425600`

### Requirement: mtp-backend-detect signals file-error on subprocess failure
`mtp-backend-detect` SHALL signal a `file-error` when `call-process` returns a non-zero exit code.

#### Scenario: mtp-detect exits with error
- **WHEN** `call-process` for `mtp-detect` returns exit code 1
- **THEN** `mtp-backend-detect` signals a `file-error`

### Requirement: mtp-backend-detect uses rx for regexp patterns
All regexp patterns used for parsing `mtp-detect` output SHALL be constructed using the `rx` macro, per project coding conventions (SPEC Section 11.5).

#### Scenario: Pattern construction
- **WHEN** `mtp-backend-detect` parses a field like `Manufacturer: Ratta`
- **THEN** the regexp used to match the line is constructed with `rx`, not a raw string regexp

### Requirement: Bus and devnum default to zero when not parseable
`:bus` and `:devnum` SHALL be extracted from USB device information in the `mtp-detect` output when present. When the USB bus/device information is not found or not parseable, both fields SHALL default to `0`.

#### Scenario: USB info present
- **WHEN** `mtp-detect` output contains USB bus/device information indicating bus 20, device 4
- **THEN** `:bus` is `20` and `:devnum` is `4`

#### Scenario: USB info absent
- **WHEN** `mtp-detect` output does not contain parseable USB bus/device information
- **THEN** `:bus` is `0` and `:devnum` is `0`
