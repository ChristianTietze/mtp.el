## 1. C Source File

- [x] 1.1 Create `mtp-module.c` with includes (`emacs-module.h`, `libmtp.h`, `string.h`), `GPL_COMPATIBLE` declaration, and `plugin_is_GPL_compatible` symbol
- [x] 1.2 Implement `Fmtp_module_init` — calls `LIBMTP_Init()`, returns `t`
- [x] 1.3 Implement `Fmtp_module_version` — returns `LIBMTP_VERSION_STRING` as Emacs string
- [x] 1.4 Implement `Fmtp_module_backend_info` — builds and returns plist `(:libmtp-version STRING :module-api-version 1)`
- [x] 1.5 Implement `emacs_module_init` — check module API compatibility, register all three functions by calling Emacs's `defalias` via `env->funcall`, call `(provide 'mtp-module)`

## 2. Build Infrastructure

- [x] 2.1 Add `MODULE_SUFFIX` variable to Makefile (detect `.dylib` vs `.so` from `module-file-suffix`)
- [x] 2.2 Add `make module` target — conditional on `pkg-config --exists libmtp`, compile with `-shared -fpic -Wall -Wextra`, print libmtp version on success, print skip message and exit 0 on absence
- [x] 2.3 Add `make check-module` target — load module in batch Emacs, call `mtp-module-backend-info`, print result
- [x] 2.4 Update `clean` target to remove compiled module (`mtp-module$(MODULE_SUFFIX)`)
- [x] 2.5 Update `.phony` to include `module` and `check-module`

## 3. Git Configuration

- [x] 3.1 Add `*.dylib` and `*.so` entries to `.gitignore`

## 4. Validation

- [x] 4.1 Run `make module` — verify compiles without warnings and prints libmtp version
- [x] 4.2 Run `make check-module` — verify module loads and prints backend info
- [x] 4.3 Run `make all` — verify existing compile + lint + test still pass (171 tests)
