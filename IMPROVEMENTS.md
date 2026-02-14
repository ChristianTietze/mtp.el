# Non-Critical Improvements

Collected during module track (Phase 7) implementation.

## Critical

- **No Tramp file-property caching in module handlers**: DD-12 says "module: no custom caching, Tramp file properties provide session cache" but the implementation uses zero `tramp-set-file-property`/`tramp-get-file-property` calls. Every `file-exists-p`, `file-attributes`, `directory-files-and-attributes` call does a full `mtp-backend-resolve-path` + `mtp-backend-list-dir` round-trip to libmtp. Dired listing a 50-file directory could mean 150+ libmtp round-trips instead of ~1. (TASK-031)

## Nice to Have

- **Virtual storage directories**: The current multi-storage approach merges all storages into a flat namespace (storage_id=0 for reads, parent's storage-id for writes). GVFS, Windows Explorer, and Android File Transfer instead show separate top-level virtual directories per storage (e.g., "Internal Storage/", "SD Card/") using storage descriptions from `LIBMTP_Get_Storage()`. This avoids potential name collisions across storages and matches user expectations on multi-storage Android devices. Would require synthesizing virtual directory entries at the root level and routing operations by storage prefix. (TASK-027)

- **Move error message convention**: Spec requires message contains "MoveObject". Design uses "MoveObject not supported" and "MoveObject failed" — both contain "MoveObject" so callers can match. Should be consistent across implementations. (TASK-029)

## Documentation

- **`defalias` terminology in tasks.md**: The OpenSpec task description says "register via defalias" which could be confused with Elisp `defalias`. In practice the C code uses `env->funcall(env, intern("defalias"), ...)` which is correct but the documentation could be clearer. (TASK-025)

- **Device plist documentation gap**: Artifacts could better clarify that `mtp-module-detect` returns raw libmtp fields (`:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id`) which is a subset of the enriched CLI plist (which also has `:storage-id`, `:storage-total`, `:storage-free`). Storage info comes from a separate `mtp-module-storage-info` call. (TASK-026)

- **Cross-verify test dependency**: The integration test comparing `mtp-module-detect` vs `mtp-backend-detect` references the CLI backend which already exists, but test should be clearly marked as requiring a real device. (TASK-026)

- **LIBMTP_destroy_file_t vs manual free**: Design doesn't specify canonical approach. Some libmtp versions may not export `LIBMTP_destroy_file_t`. Implementation should choose one pattern and document the choice. (TASK-027)
