## Why

`mtp-module-detect` opens each raw device via `LIBMTP_Open_Raw_Device_Uncached` to read MTP-level metadata (manufacturer, model, serial). When this open fails (USB contention, `libusb_claim_interface` error), the function falls back to USB descriptor-level info: manufacturer becomes "Various", model becomes the chipset name (e.g., "Anbernic RG353P (MTP)"), and serial defaults to "0". This phantom device gets persisted in `mtp-known-devices` via `mtp-device-register`, polluting the device registry and causing `mtp-jump` to construct Tramp paths with the wrong device name.

## What Changes

- `Fmtp_module_detect` in `mtp-module.c` SHALL skip devices where `LIBMTP_Open_Raw_Device_Uncached` returns NULL instead of falling back to USB descriptor info
- The existing test expectation that all raw-detected devices appear in the result list changes: only successfully opened devices are included

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `module-device-lifecycle`: The `mtp-module-detect` requirement changes to specify that devices which cannot be opened are excluded from the result list rather than returned with USB-descriptor fallback data

## Impact

- `lisp/mtp-module.c`: `Fmtp_module_detect` loop body — skip iteration on failed open
- Existing integration tests that cross-verify module vs CLI detect may see fewer devices from the module when USB contention occurs (this is correct behavior)
