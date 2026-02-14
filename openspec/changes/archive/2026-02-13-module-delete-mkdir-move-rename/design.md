## Context

The dynamic module (`mtp-module.c`) currently implements read-side operations (detect, open, close, list-dir, resolve-path, get-metadata) and file transfer (get-file, send-file). It links against libmtp and exposes functions to Emacs via the dynamic module API using `user-ptr` device handles.

Four mutation operations remain: delete, mkdir, move, and rename. These map directly to libmtp C functions and follow the same patterns already established in the codebase: validate the device handle, call the libmtp function, signal `file-error` on failure using `signal_mtp_error`, return a success value.

The existing helpers `validate_alive_handle` and `signal_mtp_error` handle all error plumbing. Each new function is self-contained with no cross-dependencies between the four operations.

## Goals / Non-Goals

**Goals:**
- Implement four C functions: `Fmtp_module_delete`, `Fmtp_module_mkdir`, `Fmtp_module_move`, `Fmtp_module_rename`
- Register them as Emacs Lisp functions in `emacs_module_init`
- Ensure move failure messages contain "MoveObject" or "not supported" so the backend dispatch layer (TASK-030) can implement three-tier rename fallback
- Add integration tests that verify mutations took effect on the device

**Non-Goals:**
- Backend dispatch integration (TASK-030)
- Tramp handler changes (TASK-031)
- Recursive directory deletion (handled at the Tramp handler layer, not in the module)
- Three-tier rename logic (that is dispatch-layer concern)

## Decisions

### 1. Delete: Simple LIBMTP_Delete_Object wrapper

`mtp-module-delete` takes HANDLE and OBJECT-ID. Calls `LIBMTP_Delete_Object(device, object_id)`. Returns `t` on success. Signals `file-error` via `signal_mtp_error` on failure.

Alternative considered: accepting a path and resolving internally. Rejected because the dispatch layer already resolves paths to object IDs before calling module functions.

### 2. Mkdir: LIBMTP_Create_Folder returning new ID

`mtp-module-mkdir` takes HANDLE, NAME (string), PARENT-ID, STORAGE-ID. Calls `LIBMTP_Create_Folder(device, name, parent_id, storage_id)`. Returns the new folder's object ID as an integer. Signals `file-error` if the returned ID is 0 (libmtp's failure indicator).

The name string must be copied via `strdup` because `LIBMTP_Create_Folder` may modify or free its name argument.

### 3. Move: LIBMTP_Move_Object with distinguishable error

`mtp-module-move` takes HANDLE, OBJECT-ID, STORAGE-ID, NEW-PARENT-ID. Calls `LIBMTP_Move_Object(device, object_id, storage_id, new_parent_id)`. Returns `t` on success. On failure, signals `file-error` with a message containing "MoveObject not supported" or "MoveObject failed" so the dispatch layer can catch the error and fall through to rename or copy+delete.

This error message contract is critical for the three-tier rename in TASK-030.

### 4. Rename: Dispatch on is-dir flag

`mtp-module-rename` takes HANDLE, OBJECT-ID, NEW-NAME (string), IS-DIR (non-nil for directories). Calls `LIBMTP_Set_Folder_Name` when IS-DIR is non-nil, `LIBMTP_Set_File_Name` otherwise. Both functions require fetching the object metadata first via `LIBMTP_Get_Filemetadata` (for files) or `LIBMTP_Get_Folder_List_For_Storage` + walk (for folders).

Alternative considered: always using `LIBMTP_Set_File_Name`. Rejected because libmtp has separate functions for files and folders, and using the wrong one results in undefined behavior on some devices.

For files: fetch `LIBMTP_file_t` via `LIBMTP_Get_Filemetadata`, then call `LIBMTP_Set_File_Name(device, file, new_name)`.
For folders: fetch `LIBMTP_folder_t` via `LIBMTP_Get_Folder_List_For_Storage` and find the folder by ID, then call `LIBMTP_Set_Folder_Name(device, folder, new_name)`.

### 5. Integration test pattern: verify-after-mutate

Each test performs an operation then queries the device to verify the result:
- Mkdir: `mtp-module-list-dir` on parent must include entry with matching `:name` and `:type 'dir`
- Delete: `mtp-module-list-dir` on parent must NOT include the deleted name
- Rename: `mtp-module-get-metadata` with same object ID returns `:name` equal to new name
- Move: `mtp-module-get-metadata` with same object ID returns `:parent-id` equal to new parent

Full lifecycle test: mkdir -> verify present -> delete -> verify gone.

## Risks / Trade-offs

**MoveObject unsupported on many devices** -> The error message contract ("MoveObject not supported") allows the dispatch layer to fall back gracefully. Integration tests that exercise move may fail on devices that don't support it, which is expected and documented.

**LIBMTP_Set_Folder_Name requires folder tree traversal** -> Must call `LIBMTP_Get_Folder_List_For_Storage` and walk the tree to find the folder struct. This is O(n) in total folders but acceptable since rename is infrequent. Alternative of caching folder structs rejected as premature optimization.

**strdup of name for LIBMTP_Create_Folder** -> libmtp may free or modify the name pointer. Using `strdup` ensures the module's copy of the string is independent. The `strdup` return value must be NULL-checked.
