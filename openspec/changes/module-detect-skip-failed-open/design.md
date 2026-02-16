## Context

`Fmtp_module_detect` iterates over raw devices from `LIBMTP_Detect_Raw_Devices`, opens each one with `LIBMTP_Open_Raw_Device_Uncached` to read MTP-level metadata, then closes it. When the open fails (USB contention, kernel driver claim failure), the code falls back to USB descriptor-level fields: vendor="Various", product="Anbernic RG353P (MTP)", serial="0". This produces a phantom device entry that pollutes `mtp-known-devices` and breaks path construction.

## Goals / Non-Goals

**Goals:**
- Devices that cannot be opened are excluded from `mtp-module-detect` results
- No phantom entries with USB descriptor fallback data

**Non-Goals:**
- Retrying failed opens (USB contention is transient; the user re-invokes)
- Logging the skip to stderr (libmtp already logs the failure)
- Cleaning up previously persisted phantom entries in `mtp-known-devices`

## Decisions

### Skip rather than fallback

When `LIBMTP_Open_Raw_Device_Uncached` returns NULL, `continue` past that device in the loop instead of building a plist from USB descriptors.

**Alternative considered**: Return the device with a sentinel serial (e.g., `:serial nil`) and let Elisp filter. Rejected — the spec already states "no required field SHALL be nil", and pushing the problem to Elisp adds complexity without benefit. The C layer knows the open failed; it should not pretend the device is usable.

**Alternative considered**: Return USB-descriptor data with a flag like `:usable nil`. Rejected — callers would need to check this everywhere. A device you can't open isn't detectable in any meaningful sense.

## Risks / Trade-offs

- [Transient USB contention hides a connected device] → Acceptable: user re-runs detection. This is better than returning wrong metadata that gets persisted permanently.
- [Fewer devices in module detect vs CLI detect during contention] → The cross-verify integration test may diverge when USB is contested. This is correct behavior — CLI `mtp-detect` opens its own session independently.
