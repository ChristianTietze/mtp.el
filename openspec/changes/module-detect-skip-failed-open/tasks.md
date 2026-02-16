## 1. C Module Change

- [x] 1.1 In `Fmtp_module_detect`, replace the USB-descriptor fallback with `continue` when `LIBMTP_Open_Raw_Device_Uncached` returns NULL
- [x] 1.2 Move `free(mfr_str)`, `free(mdl_str)`, `free(serial_str)` cleanup so skipped iterations don't leak or free uninitialized pointers
- [x] 1.3 Track actual device count separately from `numdevs` so the final list has the correct length

## 2. Tests

- [x] 2.1 Add ERT test verifying `mtp-module-detect` returns no plist with serial "0" (unit test, mock not needed — structural check on real output)
- [x] 2.2 Verify `make all` passes (compile + lint + test)

## 3. Cleanup

- [x] 3.1 Remove the stale Anbernic entry from `dev/init.el` custom-set-variables so interactive testing starts clean
