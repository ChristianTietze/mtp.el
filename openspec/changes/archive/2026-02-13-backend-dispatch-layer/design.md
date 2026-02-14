## Context

mtp-backend.el currently contains seven public CLI functions that wrap libmtp CLI tools via call-process. The dynamic module (mtp-module.c) is complete with 18 exported functions. mtp-tramp.el calls backend functions by their current names (e.g., `mtp-backend-detect`, `mtp-backend-get-file`). The dispatch layer must be inserted transparently so that all existing callers and tests continue working without modification.

Current public functions in mtp-backend.el:
- `mtp-backend-detect` (program)
- `mtp-backend-list-files` (program)
- `mtp-backend-list-folders` (program)
- `mtp-backend-get-file` (program object-id local-path)
- `mtp-backend-send-file` (program local-path parent-id storage-id)
- `mtp-backend-delete-file` (program object-id)
- `mtp-backend-make-directory` (program name parent-id storage-id)
- `mtp-backend-rename-file` (get-program send-program del-program source-id dest-parent-id dest-storage-id new-name)

Module functions available when mtp-module is loaded:
- `mtp-module-detect`, `mtp-module-open`, `mtp-module-close`, `mtp-module-handle-alive-p`
- `mtp-module-storage-info`, `mtp-module-list-dir`, `mtp-module-resolve-path`, `mtp-module-get-metadata`
- `mtp-module-get-file`, `mtp-module-send-file`, `mtp-module-delete`, `mtp-module-mkdir`
- `mtp-module-move`, `mtp-module-rename`, `mtp-module-backend-info`, `mtp-module-version`

## Goals / Non-Goals

**Goals:**
- All existing mtp-tramp.el callers continue calling `mtp-backend-*` functions unchanged
- All existing ERT tests pass without modification
- Module backend used automatically when mtp-module is loadable
- Dynamic binding override `(let ((mtp-backend-type 'cli)) ...)` works for testing
- tramp-message at verbosity 3 for every dispatch call
- Three-tier rename for module backend with per-tier logging
- `mtp-backend-info` returns diagnostic plist for either backend
- Package loads successfully with module-only, CLI-only, or both

**Non-Goals:**
- Modifying mtp-tramp.el handler logic (that is TASK-031)
- Adding module code paths to Tramp handlers (TASK-031)
- Changing the C module interface
- Per-directory listing dispatch (module's list-dir is exposed but Tramp handler changes are TASK-031)

## Decisions

### 1. Rename strategy: `-cli` suffix on existing functions

Rename all existing public CLI functions by appending `-cli` to the function name. The original names become dispatch wrappers. Internal/private functions (prefixed `mtp--`) remain unchanged since they are CLI-specific parsing helpers.

Functions renamed:
- `mtp-backend-detect` -> `mtp-backend-detect-cli`
- `mtp-backend-list-files` -> `mtp-backend-list-files-cli`
- `mtp-backend-list-folders` -> `mtp-backend-list-folders-cli`
- `mtp-backend-get-file` -> `mtp-backend-get-file-cli`
- `mtp-backend-send-file` -> `mtp-backend-send-file-cli`
- `mtp-backend-delete-file` -> `mtp-backend-delete-file-cli`
- `mtp-backend-make-directory` -> `mtp-backend-make-directory-cli`
- `mtp-backend-rename-file` -> `mtp-backend-rename-file-cli`

Alternative: Use `cl-defgeneric`/`cl-defmethod`. Rejected per DD-03 in SPEC.md — overkill for two backends.

### 2. Dispatch via pcase on mtp-backend-type

Each dispatch function uses `(pcase mtp-backend-type ('module ...) ('cli ...))`. The variable `mtp-backend-type` is a `defvar` set at load time. Dynamic binding via `let` naturally overrides it.

### 3. Dispatch function signatures

The dispatch functions keep the same parameter signatures as the current CLI functions. The CLI path passes arguments through to the `-cli` function. The module path extracts what it needs (e.g., device handle from a Tramp connection property or the vec parameter).

For operations that need the module device handle, the dispatch function accepts an additional optional VEC parameter that is used only in the module path to retrieve the handle from `(tramp-get-connection-property vec "mtp-device-handle")`.

Key signature changes:
- `mtp-backend-detect` — no change (module: `mtp-module-detect`, cli: `mtp-backend-detect-cli program`)
- `mtp-backend-get-file` — adds optional VEC; module path: `(mtp-module-get-file handle object-id local-path)`
- `mtp-backend-send-file` — adds optional VEC; module path: `(mtp-module-send-file handle local-path parent-id storage-id filename)`
- `mtp-backend-delete-file` — adds optional VEC; module path: `(mtp-module-delete handle object-id)`
- `mtp-backend-make-directory` — adds optional VEC; module path: `(mtp-module-mkdir handle name parent-id storage-id)`
- `mtp-backend-rename-file` — restructured for three-tier strategy in module path

### 4. Three-tier rename for module

The module rename dispatch implements:
1. `mtp-module-move` (MoveObject) — try first, catch `file-error` on unsupported
2. `mtp-module-rename` (SetObjectPropValue) — if same-dir rename, catch `file-error`
3. `mtp-module-get-file` + `mtp-module-send-file` + `mtp-module-delete` — copy+delete fallback

Each tier attempt logged via `tramp-message` at verbosity 3:
- "MTP rename: trying MoveObject"
- "MTP rename: MoveObject unsupported, trying SetObjectPropValue"
- "MTP rename: fallback to copy+delete"

### 5. Load-time backend detection and relaxed dependency check

At load time:
```
(defvar mtp-backend-type
  (if (require 'mtp-module nil t) 'module 'cli))
```

The existing `mtp-backend-check-dependencies` is relaxed: if `mtp-backend-type` is `'module`, skip the CLI executable check. If `'cli`, check as before. The overall requirement: at least one backend must be available.

### 6. mtp-backend-info diagnostic

Returns a plist depending on backend type:
- Module: `(:type module :libmtp-version "1.1.22" :module-api-version 1)` — delegates to `mtp-module-backend-info`
- CLI: `(:type cli :programs (:mtp-detect "/path" :mtp-files "/path" ...))` — uses `executable-find`

### 7. New module-only dispatch functions

Functions that exist only for the module path but are exposed through dispatch:
- `mtp-backend-open` — module: `mtp-module-open`, cli: returns nil
- `mtp-backend-close` — module: `mtp-module-close`, cli: no-op
- `mtp-backend-list-dir` — module: `mtp-module-list-dir`, cli: not applicable (returns nil or error)
- `mtp-backend-resolve-path` — module: `mtp-module-resolve-path`, cli: not applicable (uses cached hash-table)

These are needed by TASK-031 when Tramp handlers gain module code paths.

## Risks / Trade-offs

- [Risk] Existing tests break if function rename misses a call site -> Mitigation: dispatch wrappers preserve exact original signatures; grep for all `mtp-backend-` references before renaming
- [Risk] tramp-message calls in dispatch require a Tramp vec, but some dispatch functions (e.g., detect) don't have one -> Mitigation: use `(tramp-message nil 3 ...)` when no vec is available, or skip logging for detect (which runs before connection is established)
- [Risk] Module loads but fails at runtime (e.g., libmtp version mismatch) -> Mitigation: `mtp-backend-type` is set based on successful `require`, not runtime test; runtime errors propagate naturally as `file-error`
- [Trade-off] Dispatch adds one function call overhead per operation -> Acceptable: MTP USB I/O is orders of magnitude slower
