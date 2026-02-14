## Why

The CLI track (Tasks 001-024) is complete with 171 passing tests. Phase 7 begins the dynamic module track. TASK-025 creates the C source scaffolding and build infrastructure so the Emacs dynamic module can link against libmtp, load into Emacs, and expose initialization/version/diagnostic functions. This is the foundation for all subsequent module tasks (026-032).

## What Changes

- Create `mtp-module.c` with Emacs dynamic module boilerplate (`emacs_module_init`, `GPL_COMPATIBLE`)
- Implement three Elisp-callable functions: `mtp-module-init` (calls `LIBMTP_Init`), `mtp-module-version` (returns `LIBMTP_VERSION_STRING`), `mtp-module-backend-info` (returns plist with `:libmtp-version` and `:module-api-version`)
- Provide `(provide 'mtp-module)` via the module init so `(featurep 'mtp-module)` works after load
- Add `make module` target to Makefile: conditional on `pkg-config --exists libmtp`, prints linked libmtp version on success, prints skip message and exits 0 on absence
- Add `make check-module` target that loads the module in batch Emacs and calls `mtp-module-backend-info`
- Add `.gitignore` entries for `*.dylib` and `*.so`

## Capabilities

### New Capabilities
- `module-scaffolding`: Emacs dynamic module C source with build infrastructure, initialization, version reporting, and diagnostic info

### Modified Capabilities

## Impact

- New file: `mtp-module.c` (C11 source, ~150-200 LOC)
- Modified file: `Makefile` (new `module` and `check-module` targets, updated `clean` target, `MODULE_SUFFIX` variable)
- Modified file: `.gitignore` (new entries for compiled module artifacts)
- System dependency: `libmtp` via `pkg-config` (already required for CLI tools)
- Build dependency: C compiler (`cc`), `pkg-config`
- No changes to existing Elisp source files
- No impact on existing 171 tests
