## 1. Delete Operation

- [x] 1.1 Implement `Fmtp_module_delete` in `mtp-module.c`: validate handle, call `LIBMTP_Delete_Object(device, object_id)`, return `t` on success, signal `file-error` via `signal_mtp_error` on failure
- [x] 1.2 Register `mtp-module-delete` in `emacs_module_init` with min 2 max 2 args and docstring

## 2. Mkdir Operation

- [x] 2.1 Implement `Fmtp_module_mkdir` in `mtp-module.c`: validate handle, extract name string, `strdup` the name (NULL-check), call `LIBMTP_Create_Folder(device, name_copy, parent_id, storage_id)`, return new folder ID as integer, signal `file-error` if returned ID is 0
- [x] 2.2 Register `mtp-module-mkdir` in `emacs_module_init` with min 4 max 4 args and docstring

## 3. Move Operation

- [x] 3.1 Implement `Fmtp_module_move` in `mtp-module.c`: validate handle, extract object_id/storage_id/new_parent_id, call `LIBMTP_Move_Object(device, object_id, storage_id, new_parent_id)`, return `t` on success, signal `file-error` with message containing "MoveObject" on failure
- [x] 3.2 Register `mtp-module-move` in `emacs_module_init` with min 4 max 4 args and docstring

## 4. Rename Operation

- [x] 4.1 Implement `Fmtp_module_rename` in `mtp-module.c`: validate handle, extract object_id and new_name string, check IS-DIR flag; for files: `LIBMTP_Get_Filemetadata` then `LIBMTP_Set_File_Name`; for folders: `LIBMTP_Get_Folder_List_For_Storage` + find by ID then `LIBMTP_Set_Folder_Name`; return `t` on success, signal `file-error` on failure, free fetched metadata
- [x] 4.2 Register `mtp-module-rename` in `emacs_module_init` with min 4 max 4 args and docstring

## 5. Build Verification

- [x] 5.1 Run `make compile` to verify `mtp-module.c` compiles without warnings with new functions

## 6. Integration Tests

- [x] 6.1 Add ERT test `mtp-test-module-delete` using verify-after-mutate: create a temp file via `mtp-module-send-file`, delete it with `mtp-module-delete`, verify `mtp-module-list-dir` on parent no longer contains the name
- [x] 6.2 Add ERT test `mtp-test-module-mkdir` using verify-after-mutate: create dir with `mtp-module-mkdir`, verify `mtp-module-list-dir` on parent includes entry with matching `:name` and `:type 'dir`, clean up by deleting the created dir
- [x] 6.3 Add ERT test `mtp-test-module-rename` using verify-after-mutate: create a temp file, rename it with `mtp-module-rename`, verify `mtp-module-get-metadata` returns `:name` equal to new name, clean up
- [x] 6.4 Add ERT test `mtp-test-module-move` using verify-after-mutate: create temp file and temp dir, move file into dir with `mtp-module-move`, verify `mtp-module-get-metadata` returns `:parent-id` equal to new parent, clean up; handle `file-error` with "MoveObject" as expected-failure on unsupported devices
- [x] 6.5 Add ERT test `mtp-test-module-lifecycle` for full lifecycle: mkdir -> verify present -> delete -> verify gone
- [x] 6.6 Run `make all` to verify compile + lint + test all pass
