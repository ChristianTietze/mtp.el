## 1. Error Stack Helper

- [x] 1.1 Add `#include <sys/stat.h>` to mtp-module.c
- [x] 1.2 Implement `signal_mtp_error` helper that extracts LIBMTP_Get_Errorstack, builds message with identifying context (snprintf into 1024-byte buffer), signals file-error, calls LIBMTP_Clear_Errorstack

## 2. Get File

- [x] 2.1 Implement `Fmtp_module_get_file` C function: validate handle, extract object-id and local-path args, call LIBMTP_Get_File_To_File, return local-path string on success, call signal_mtp_error with object-id on failure
- [x] 2.2 Register `mtp-module-get-file` in emacs_module_init by calling `defalias` via `env->funcall` with min/max args 3/3 and docstring

## 3. Send File

- [x] 3.1 Implement `Fmtp_module_send_file` C function: validate handle, extract local-path/parent-id/storage-id/filename args, stat() local file (signal file-error on failure), allocate LIBMTP_file_t via LIBMTP_new_file_t, set filename/filesize/filetype/parent_id/storage_id, call LIBMTP_Send_File_From_File, return item_id on success, call signal_mtp_error with parent-id on failure, free metadata struct in all paths
- [x] 3.2 Register `mtp-module-send-file` in emacs_module_init by calling `defalias` via `env->funcall` with min/max args 5/5 and docstring

## 4. Integration Tests

- [x] 4.1 Add SHA-256 round-trip integrity test: send a test file, get it back to different path, compare secure-hash results
- [x] 4.2 Add post-send metadata verification test: send file, get-metadata on returned ID, verify :name matches filename and :size matches local size
- [x] 4.3 Add zero-byte file round-trip test: send empty file, get back, verify size 0
- [x] 4.4 Add get-file error test: call with bogus object-id (4294967295), verify file-error signaled with message containing the object-id
- [x] 4.5 Add send-file error test: call with bogus parent-id (4294967295), verify file-error signaled with message containing the parent-id

## 5. Build Verification

- [x] 5.1 Run `make compile` to verify mtp-module.c compiles without warnings
- [x] 5.2 Run `make all` to verify full build (compile + lint + test) passes
