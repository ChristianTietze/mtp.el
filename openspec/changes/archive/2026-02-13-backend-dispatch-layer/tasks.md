## 1. Rename existing CLI functions

- [x] 1.1 Rename `mtp-backend-detect` to `mtp-backend-detect-cli` in mtp-backend.el
- [x] 1.2 Rename `mtp-backend-list-files` to `mtp-backend-list-files-cli` in mtp-backend.el
- [x] 1.3 Rename `mtp-backend-list-folders` to `mtp-backend-list-folders-cli` in mtp-backend.el
- [x] 1.4 Rename `mtp-backend-get-file` to `mtp-backend-get-file-cli` in mtp-backend.el
- [x] 1.5 Rename `mtp-backend-send-file` to `mtp-backend-send-file-cli` in mtp-backend.el
- [x] 1.6 Rename `mtp-backend-delete-file` to `mtp-backend-delete-file-cli` in mtp-backend.el
- [x] 1.7 Rename `mtp-backend-make-directory` to `mtp-backend-make-directory-cli` in mtp-backend.el
- [x] 1.8 Rename `mtp-backend-rename-file` to `mtp-backend-rename-file-cli` in mtp-backend.el
- [ ] 1.9 Verify `make test` passes with renamed functions (tests will fail until dispatch wrappers are added)

## 2. Add backend type detection and dispatch infrastructure

- [x] 2.1 Add `(require 'tramp)` to mtp-backend.el for tramp-message access
- [x] 2.2 Add `defvar mtp-backend-type` with load-time detection via `(require 'mtp-module nil t)`
- [x] 2.3 Add `mtp-backend--dispatch-log` helper that emits tramp-message at verbosity 3

## 3. Create dispatch wrapper functions

- [x] 3.1 Create `mtp-backend-detect` dispatch: module calls `mtp-module-detect`, cli calls `mtp-backend-detect-cli`
- [x] 3.2 Create `mtp-backend-list-files` dispatch: cli calls `mtp-backend-list-files-cli` (module path N/A, returns nil)
- [x] 3.3 Create `mtp-backend-list-folders` dispatch: cli calls `mtp-backend-list-folders-cli` (module path N/A, returns nil)
- [x] 3.4 Create `mtp-backend-get-file` dispatch: module calls `mtp-module-get-file` via device handle from VEC, cli calls `mtp-backend-get-file-cli`
- [x] 3.5 Create `mtp-backend-send-file` dispatch: module calls `mtp-module-send-file` via device handle from VEC, cli calls `mtp-backend-send-file-cli`
- [x] 3.6 Create `mtp-backend-delete-file` dispatch: module calls `mtp-module-delete` via device handle from VEC, cli calls `mtp-backend-delete-file-cli`
- [x] 3.7 Create `mtp-backend-make-directory` dispatch: module calls `mtp-module-mkdir` via device handle from VEC, cli calls `mtp-backend-make-directory-cli`
- [x] 3.8 Create `mtp-backend-rename-file` dispatch: module uses three-tier strategy, cli calls `mtp-backend-rename-file-cli`
- [x] 3.9 Verify `make test` passes — all existing tests should pass through dispatch wrappers to CLI functions

## 4. Three-tier rename for module path

- [x] 4.1 Implement tier 1: try `mtp-module-move`, catch file-error on unsupported
- [x] 4.2 Implement tier 2: if same-directory rename, try `mtp-module-rename`, catch file-error
- [x] 4.3 Implement tier 3: copy+delete fallback via `mtp-module-get-file` + `mtp-module-send-file` + `mtp-module-delete`
- [x] 4.4 Add tramp-message logging for each tier attempted

## 5. Module-only dispatch functions

- [x] 5.1 Create `mtp-backend-open` dispatch: module calls `mtp-module-open`, cli returns nil
- [x] 5.2 Create `mtp-backend-close` dispatch: module calls `mtp-module-close`, cli is no-op
- [x] 5.3 Create `mtp-backend-list-dir` dispatch: module calls `mtp-module-list-dir`, cli returns nil
- [x] 5.4 Create `mtp-backend-resolve-path` dispatch: module calls `mtp-module-resolve-path`, cli returns nil

## 6. Diagnostic and dependency functions

- [x] 6.1 Implement `mtp-backend-info`: returns plist with `:type`, version info, and program paths
- [x] 6.2 Relax `mtp-backend-check-dependencies`: succeed if either module or CLI tools available, fail only when neither

## 7. ERT tests

- [x] 7.1 Test `mtp-backend-type` is `'module` when module is loaded, `'cli` otherwise
- [x] 7.2 Test `mtp-backend-info` returns valid plist for CLI backend
- [x] 7.3 Test `mtp-backend-info` returns valid plist for module backend (skip-unless module)
- [x] 7.4 Test forced override via dynamic binding: `(let ((mtp-backend-type 'cli)) ...)` routes to CLI
- [x] 7.5 Test dispatch functions route to CLI path when mtp-backend-type is 'cli (verify -cli suffix functions are called)
- [x] 7.6 Test three-tier rename logging (mock module functions, verify tier transitions)
- [x] 7.7 Verify all existing CLI tests pass unchanged with `make test`

## 8. Final validation

- [x] 8.1 Run `make all` (compile + lint + test) — all must pass
- [x] 8.2 Verify `M-x describe-variable mtp-backend-type` shows active backend
- [x] 8.3 Verify dispatch logs are visible in tramp debug buffer
