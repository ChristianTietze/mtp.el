## 1. Device Handle Wrapper Struct

- [x] 1.1 Define `mtp_device_handle` struct wrapping `LIBMTP_mtpdevice_t*` with a null flag, and implement the GC finalizer function that calls `LIBMTP_Release_Device` and nullifies the pointer

## 2. Device Detection

- [x] 2.1 Implement `Fmtp_module_detect`: call `LIBMTP_Detect_Raw_Devices`, iterate raw devices to build a list of plists with `:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id`, free the raw device array

## 3. Device Open/Close Lifecycle

- [x] 3.1 Implement `Fmtp_module_open`: take bus/devnum integers, re-enumerate raw devices, find matching device, call `LIBMTP_Open_Raw_Device_Uncached`, wrap in `mtp_device_handle`, return `user-ptr` with finalizer; signal `file-error` with bus/devnum on failure
- [x] 3.2 Implement `Fmtp_module_close`: extract `mtp_device_handle` from `user-ptr`, call `LIBMTP_Release_Device` if non-null, nullify pointer, return `t`; no-op if already null
- [x] 3.3 Implement `Fmtp_module_handle_alive_p`: extract `mtp_device_handle`, return `t` if pointer non-null, `nil` otherwise

## 4. Storage Enumeration

- [x] 4.1 Implement `Fmtp_module_storage_info`: validate handle is alive (signal `file-error` if not), call `LIBMTP_Get_Storage`, walk linked list building plists with `:id`, `:description`, `:capacity`, `:free-space`

## 5. Debug Level Control

- [x] 5.1 Implement `Fmtp_module_debug_level`: take integer 0-9, call `LIBMTP_Set_Debug`, return `t`

## 6. Module Registration

- [x] 6.1 Register all 6 new functions in `emacs_module_init` by calling `defalias` via `env->funcall`, update function count and add docstrings

## 7. ERT Tests

- [x] 7.1 Add unit test: `mtp-module-detect` returns structurally valid plists (mock at Elisp boundary — when module is available, call detect and verify every plist has all required keys with non-nil values, correct types for `:bus`/`:devnum`/`:vendor-id`/`:product-id`)
- [x] 7.2 Add unit test: `mtp-module-open` with nonexistent bus/devnum (255, 255) signals `file-error` with message containing the bus/devnum values
- [x] 7.3 Add unit test: `mtp-module-handle-alive-p` returns nil after `mtp-module-close`
- [x] 7.4 Add unit test: `mtp-module-handle-alive-p` returns nil after `(garbage-collect)` collects an unreferenced handle
- [x] 7.5 Add integration test (tagged, requires device): cross-verify `mtp-module-detect` and CLI `mtp-backend-detect` return matching `:manufacturer`, `:model`, `:serial` values

## 8. Build Verification

- [x] 8.1 Run `make module` to verify compilation without warnings
- [x] 8.2 Run `make check-module` to verify module loads
- [x] 8.3 Run `make all` to verify no regressions in existing tests
