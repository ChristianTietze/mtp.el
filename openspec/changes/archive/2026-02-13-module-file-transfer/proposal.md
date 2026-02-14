## Why

TASK-028 adds file transfer (download and upload) to the dynamic module backend. Without these two functions, the module cannot serve the Tramp handlers for `file-local-copy`, `copy-file`, and `write-region`, leaving the CLI subprocess path as the only option for moving data between Emacs and MTP devices.

## What Changes

- Add `mtp-module-get-file` C function: downloads an MTP object by object-id to a local path via `LIBMTP_Get_File_To_File`
- Add `mtp-module-send-file` C function: uploads a local file to an MTP device via `LIBMTP_Send_File_From_File`, building a `LIBMTP_file_t` struct with `stat()`-derived filesize, returning the new object's `item_id`
- Both functions validate the device handle via `validate_alive_handle`, check libmtp return codes, extract the error stack on failure, and signal `file-error` with identifying context (object-id or parent-id)
- Register both functions via `defalias` in `emacs_module_init`
- Add integration ERT tests: SHA-256 round-trip integrity, zero-byte file round-trip, post-send metadata verification, error cases with bogus object/parent IDs

## Capabilities

### New Capabilities
- `module-file-transfer`: File download (`get-file`) and upload (`send-file`) via the dynamic module's persistent libmtp connection

### Modified Capabilities

## Impact

- `mtp-module.c`: Two new C functions plus their `defalias` registrations in `emacs_module_init`
- `test/mtp-test.el`: New integration ERT tests (require real device)
- libmtp C API additions: `LIBMTP_Get_File_To_File`, `LIBMTP_Send_File_From_File`, `LIBMTP_new_file_t`, `LIBMTP_destroy_file_t`, `LIBMTP_Get_Errorstack`, `LIBMTP_Clear_Errorstack`
- System header addition: `<sys/stat.h>` for `stat()` in send-file
- Enables TASK-030 (backend dispatch) to wire these functions into the Tramp handler alist
