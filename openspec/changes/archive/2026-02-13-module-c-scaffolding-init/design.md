## Context

mtp.el is an Emacs Lisp package providing MTP device access via Tramp. The CLI track (Tasks 001-024, 171 tests) is complete. Phase 7 adds an optional Emacs dynamic module (`mtp-module.c`) that links directly against the libmtp C library for persistent connections and per-directory listing.

TASK-025 is the first module task: create the C source scaffolding, the three simplest exported functions (init, version, backend-info), and the build infrastructure. All subsequent module tasks (026-032) build on this foundation.

The existing Makefile has a `tools` target that already uses `pkg-config --exists libmtp` as a pattern. The spec (Section 7.3) provides the exact Makefile snippet for the `module` and `check-module` targets.

## Goals / Non-Goals

**Goals:**
- Compilable `mtp-module.c` that links against libmtp and loads into Emacs
- `emacs_module_init` that registers three function symbols and provides `mtp-module` feature
- `mtp-module-init` calls `LIBMTP_Init()` and returns `t`
- `mtp-module-version` returns `LIBMTP_VERSION_STRING` as an Emacs string
- `mtp-module-backend-info` returns a plist `(:libmtp-version STRING :module-api-version 1)`
- `make module` target conditional on libmtp availability (graceful skip)
- `make check-module` target for load verification
- `.gitignore` entries for compiled module artifacts

**Non-Goals:**
- Device detection, open/close, file operations (TASK-026+)
- The `mtp-module.el` Elisp loader shim (TASK-032)
- CI integration for module builds (TASK-032)
- Any changes to existing Elisp files

## Decisions

**D1: C11 standard with `-Wall -Wextra -Wpedantic`**
Matches the spec's technology stack (C11). Strict warnings catch issues at compile time. The existing `tools` target uses `-Wall -Wextra -std=c99`; module uses C11 for `<stdbool.h>` and potential future use of anonymous structs.

Alternative: C99 like the tools target. Rejected because C11 is spec-mandated and emacs-module.h benefits from C11 features.

**D2: Single source file `mtp-module.c`**
All module functions in one file. The spec lists `mtp-module.c` as the only C source. At ~150-200 LOC for scaffolding (growing to ~600-800 LOC by TASK-029), a single file is manageable and simplifies the build.

Alternative: Split into multiple .c files with a header. Premature for the current scope.

**D3: `MODULE_SUFFIX` derived from `module-file-suffix`**
The Makefile sets `MODULE_SUFFIX` based on the platform (`.dylib` on macOS, `.so` on Linux). The spec snippet shows this approach. The `check-module` target uses batch Emacs which resolves the correct suffix at runtime via `(require 'mtp-module)`.

**D4: `provide` feature from C via `Fprovide`**
The module calls `emacs_env->intern(env, "provide")` and `emacs_env->funcall` to execute `(provide 'mtp-module)` at the end of `emacs_module_init`. This enables `(featurep 'mtp-module)` and `(require 'mtp-module nil t)` to work correctly for backend dispatch.

Alternative: Rely on an Elisp wrapper to provide the feature. Rejected because the module must be self-contained for TASK-025; the Elisp shim comes in TASK-032.

**D5: Module API version starts at 1**
`:module-api-version` in the backend-info plist is an integer starting at 1. This enables future dispatch decisions in `mtp-backend.el` based on module capabilities.

**D6: Compiler flags include `-shared -fpic` per spec**
The spec's Makefile snippet uses `cc -shared -fpic`. On macOS this produces a `.dylib`. The `-fpic` flag is required for position-independent code in shared libraries.

## Risks / Trade-offs

**[Risk] Module crashes Emacs on load** → Minimal surface area in TASK-025 (only `LIBMTP_Init`, version string, plist construction). No device I/O. `make check-module` validates load before any manual use.

**[Risk] libmtp version string format varies** → `LIBMTP_VERSION_STRING` is a compile-time macro defined by libmtp headers. Always a string literal. No runtime variability.

**[Risk] `emacs-module.h` API differences across Emacs versions** → We target Emacs 28.1+ which provides module API version 2+. The scaffolding functions use only basic API (intern, make_string, make_integer, funcall, list). No version-specific features needed.

**[Trade-off] No error stack checking in scaffolding** → `LIBMTP_Init()` returns void, `LIBMTP_VERSION_STRING` is a compile-time constant. Error stack checking pattern established here but not exercised until TASK-026.
