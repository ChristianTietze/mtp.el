## Why

The dynamic module scaffolding (TASK-025) established a compiled C module that loads into Emacs and links against libmtp. The module currently only exposes version/diagnostic functions. To be useful as a backend, it needs the foundational device lifecycle operations: detection, connection open/close, handle management, storage enumeration, and debug level control. These are prerequisites for all subsequent module-based file operations (TASK-027 through TASK-029).

## What Changes

- Add `mtp-module-detect` to enumerate raw MTP devices via `LIBMTP_Detect_Raw_Devices`, returning a list of plists with `:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id` (raw libmtp fields, a subset of the CLI backend's enriched plist which also includes storage-id, storage-total, storage-free)
- Add `mtp-module-open` taking bus/devnum integers, finding the matching raw device, calling `LIBMTP_Open_Raw_Device_Uncached`, and returning a `user-ptr` with a GC finalizer that releases the device
- Add `mtp-module-close` to explicitly release a device handle (safe to call multiple times)
- Add `mtp-module-handle-alive-p` to check whether a handle's internal pointer is non-null
- Add `mtp-module-storage-info` to enumerate storage volumes on an open device via `LIBMTP_Get_Storage`
- Add `mtp-module-debug-level` to set libmtp debug verbosity (0-9) via `LIBMTP_Set_Debug`
- Add ERT tests validating plist structure, error signaling, and handle lifecycle

## Capabilities

### New Capabilities
- `module-device-lifecycle`: Device detection, connection open/close, handle validity checking, storage enumeration, and debug level control via the C dynamic module

### Modified Capabilities

## Impact

- `mtp-module.c`: Extended with 6 new C functions and their `defalias` registrations in `emacs_module_init`
- `test/mtp-test.el`: New ERT tests for module functions (unit tests mock at Elisp boundary; integration tests require real device)
- libmtp C API: Uses `LIBMTP_Detect_Raw_Devices`, `LIBMTP_Open_Raw_Device_Uncached`, `LIBMTP_Release_Device`, `LIBMTP_Get_Storage`, `LIBMTP_Set_Debug`, `LIBMTP_Get_Errorstack`, `LIBMTP_Clear_Errorstack`
- `user-ptr` with finalizer: Enables GC-safe device handle management
