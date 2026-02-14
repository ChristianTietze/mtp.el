# Non-Critical Improvements

Collected during module track (Phase 7) implementation.

## Critical

- **Hardcoded Emacs include path**: Implementation adds `/opt/homebrew/Cellar/emacs-plus@30/30.2/include` for `emacs-module.h`. This is machine-specific. Should detect via `pkg-config emacs` or make it configurable. (TASK-025)

- **Serial number hardcoded to "0"**: `mtp-module-detect` sets `:serial` to `"0"` rather than extracting from LIBMTP device info. This may need fixing when devices with real serial numbers are tested — the CLI backend extracts serial from `mtp-detect` output. (TASK-026)

- **Folder tree cleanup**: `LIBMTP_Get_Folder_List_For_Storage` returns a tree (sibling/child pointers), not a simple linked list. Needs recursive free or `LIBMTP_destroy_folder_t()` if available. Must verify cleanup on all paths. (TASK-029)

## Nice to Have

- **Compiler flag divergence**: Artifacts specify `-Wall -Wextra -Wpedantic` but SPEC.md Section 7.3 only shows `-Wall -Wextra`. Currently using `-Wall -Wextra` in Makefile. Consider adding `-Wpedantic` for stricter C11 compliance. (TASK-025)

- **Explicit `-std=c11` flag**: SPEC.md Section 3 declares C11 but Makefile relies on compiler defaults. Consider adding `-std=c11` explicitly for portability across compiler versions. (TASK-025)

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
