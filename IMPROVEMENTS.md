# Non-Critical Improvements

Collected during module track (Phase 7) implementation.

## Critical

- **No Tramp file-property caching in module handlers**: DD-12 says "module: no custom caching, Tramp file properties provide session cache" but the implementation uses zero `tramp-set-file-property`/`tramp-get-file-property` calls. Every `file-exists-p`, `file-attributes`, `directory-files-and-attributes` call does a full `mtp-backend-resolve-path` + `mtp-backend-list-dir` round-trip to libmtp. Dired listing a 50-file directory could mean 150+ libmtp round-trips instead of ~1. (TASK-031)

- **`signal_mtp_error` signals `file-error` with a string, not a list**: Emacs convention for `file-error` is `(signal 'file-error (list "message" ...))` but the C code passes a bare string via `env->non_local_exit_signal`. `(should-error ... :type 'file-error)` catches it, but `file-error-message` and Tramp's error handling may not extract the message correctly. The data arg should be wrapped in a list. (TASK-025)

## Nice to Have

- **Debug level defcustom wrapping**: `mtp-module-debug-level` is a raw C function (0-9 integer). Needs a `defcustom` with `:set` function in `mtp.el` eventually. (TASK-026)

- **Module tests always skip in `make test`**: All TASK-026 ERT tests use `skip-unless (featurep 'mtp-module)` but `make test` doesn't load the compiled module. Consider adding a `make test-module` target or loading the module in test setup when available. (TASK-026)

- **Path edge cases**: resolve-path doesn't explicitly handle double slashes ("//"), trailing slashes, or relative paths. Should be hardened if real-world paths include these. (TASK-027)

- **Storage ID zero behavior**: DA-10 notes `storage_id=0` may not work on all devices. No test validates multi-storage behavior. Should be documented as a known limitation or tested with multi-storage devices. (TASK-027)

- **Move error message convention**: Spec requires message contains "MoveObject". Design uses "MoveObject not supported" and "MoveObject failed" — both contain "MoveObject" so callers can match. Should be consistent across implementations. (TASK-029)

## Documentation

- **`defalias` terminology in tasks.md**: The OpenSpec task description says "register via defalias" which could be confused with Elisp `defalias`. In practice the C code uses `env->funcall(env, intern("defalias"), ...)` which is correct but the documentation could be clearer. (TASK-025)

- **Device plist documentation gap**: Artifacts could better clarify that `mtp-module-detect` returns raw libmtp fields (`:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id`) which is a subset of the enriched CLI plist (which also has `:storage-id`, `:storage-total`, `:storage-free`). Storage info comes from a separate `mtp-module-storage-info` call. (TASK-026)

- **Cross-verify test dependency**: The integration test comparing `mtp-module-detect` vs `mtp-backend-detect` references the CLI backend which already exists, but test should be clearly marked as requiring a real device. (TASK-026)

- **LIBMTP_destroy_file_t vs manual free**: Design doesn't specify canonical approach. Some libmtp versions may not export `LIBMTP_destroy_file_t`. Implementation should choose one pattern and document the choice. (TASK-027)
