## Why

mtp-backend.el currently exposes only CLI-based functions (call-process wrappers around libmtp CLI tools). The dynamic module (mtp-module.c, TASK-025 through TASK-029) is complete and provides persistent connections, per-directory listing, and native move/rename. A dispatch layer is needed so that mtp-tramp.el callers continue using the same `mtp-backend-*` function names while transparently routing to either the module or CLI backend based on availability. This is the prerequisite for TASK-031 (Tramp handler module path) and enables the three-tier rename strategy (move -> rename -> copy+delete) for the module backend.

## What Changes

- Rename all existing CLI functions in mtp-backend.el with `-cli` suffix (e.g., `mtp-backend-detect` becomes `mtp-backend-detect-cli`)
- Add `mtp-backend-type` defvar set at load time based on `(require 'mtp-module nil t)` success
- Create dispatch functions that keep the original `mtp-backend-*` names, branching on `mtp-backend-type` via `pcase`
- Emit `tramp-message` at verbosity 3 for every dispatch call
- Implement three-tier rename strategy for module path: MoveObject -> SetObjectPropValue -> copy+delete, with per-tier logging
- Add `mtp-backend-info` diagnostic function returning backend type and version details
- Add new dispatch functions for module-only operations: `mtp-backend-open`, `mtp-backend-close`, `mtp-backend-list-dir`, `mtp-backend-resolve-path`
- Relax dependency check: succeed if EITHER module OR CLI tools are available; fail only when neither is present
- Support forced override via `(let ((mtp-backend-type 'cli)) ...)` for testing

## Capabilities

### New Capabilities
- `backend-dispatch`: Backend dispatch layer in mtp-backend.el that routes calls to module or CLI based on mtp-backend-type, with tramp-message logging, three-tier rename for module, diagnostic info, and dynamic binding override support

### Modified Capabilities

## Impact

- `mtp-backend.el`: Major refactor — all public functions renamed with `-cli` suffix, new dispatch functions added, new module-path functions, load-time detection logic
- `test/mtp-test.el`: New ERT tests for dispatch, backend-type detection, forced override, backend-info. All existing CLI tests must continue passing unchanged (they call the original function names which now dispatch to CLI)
- `mtp-tramp.el`: No changes — all callers continue using `mtp-backend-*` function names which are now dispatch wrappers
- Runtime dependency: `mtp-module.dylib` optional — package loads and works with CLI-only or module-only or both
