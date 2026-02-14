# Backend Dispatch Layer

## Purpose

Provide a unified dispatch layer in mtp-backend.el that routes file operations to either the dynamic module backend (mtp-module) or the CLI backend (libmtp tools) based on availability and configuration. This enables smooth coexistence and runtime switching between the two backends.

## Requirements

### Requirement: Backend type detection at load time
mtp-backend.el SHALL set `mtp-backend-type` to `'module` when `(require 'mtp-module nil t)` succeeds, and to `'cli` otherwise. This detection SHALL occur at file load time via `defvar`.

#### Scenario: Module available
- **WHEN** mtp-module feature is loadable
- **THEN** `mtp-backend-type` equals `'module`

#### Scenario: Module not available
- **WHEN** mtp-module feature is not loadable
- **THEN** `mtp-backend-type` equals `'cli`

### Requirement: Dynamic binding override
`mtp-backend-type` SHALL be overridable via dynamic binding `(let ((mtp-backend-type 'cli)) ...)` so that tests can force a specific backend path regardless of module availability.

#### Scenario: Force CLI backend via dynamic binding
- **WHEN** code executes within `(let ((mtp-backend-type 'cli)) ...)`
- **THEN** all dispatch functions route to the CLI path

#### Scenario: Force module backend via dynamic binding
- **WHEN** code executes within `(let ((mtp-backend-type 'module)) ...)`
- **THEN** all dispatch functions route to the module path

### Requirement: CLI functions renamed with -cli suffix
All existing public CLI backend functions SHALL be renamed with a `-cli` suffix. The original function names SHALL become dispatch wrappers.

#### Scenario: Renamed functions exist
- **WHEN** mtp-backend.el is loaded
- **THEN** functions `mtp-backend-detect-cli`, `mtp-backend-list-files-cli`, `mtp-backend-list-folders-cli`, `mtp-backend-get-file-cli`, `mtp-backend-send-file-cli`, `mtp-backend-delete-file-cli`, `mtp-backend-make-directory-cli`, `mtp-backend-rename-file-cli` are all defined

#### Scenario: Original names dispatch correctly
- **WHEN** `mtp-backend-detect` is called with `mtp-backend-type` set to `'cli`
- **THEN** it delegates to `mtp-backend-detect-cli`

### Requirement: Dispatch functions branch on mtp-backend-type
Each dispatch function SHALL use `pcase` on `mtp-backend-type` to route to the module or CLI implementation.

#### Scenario: Detect dispatches to module
- **WHEN** `mtp-backend-type` is `'module` and `mtp-backend-detect` is called
- **THEN** it calls `mtp-module-detect`

#### Scenario: Detect dispatches to CLI
- **WHEN** `mtp-backend-type` is `'cli` and `mtp-backend-detect` is called with a program argument
- **THEN** it calls `mtp-backend-detect-cli` with that program

#### Scenario: Get-file dispatches to module
- **WHEN** `mtp-backend-type` is `'module` and `mtp-backend-get-file` is called with a VEC parameter
- **THEN** it retrieves the device handle from connection property `"mtp-device-handle"` and calls `mtp-module-get-file`

#### Scenario: Delete dispatches to module
- **WHEN** `mtp-backend-type` is `'module` and `mtp-backend-delete-file` is called with a VEC parameter
- **THEN** it retrieves the device handle and calls `mtp-module-delete`

### Requirement: Tramp message logging at dispatch boundary
Every dispatch function call SHALL emit a `tramp-message` at verbosity level 3 describing the dispatch: backend type, operation, and key parameters.

#### Scenario: Module dispatch logs
- **WHEN** a dispatch function routes to the module path
- **THEN** a tramp-message at level 3 is emitted containing "[module]" and the operation name

#### Scenario: CLI dispatch logs
- **WHEN** a dispatch function routes to the CLI path
- **THEN** a tramp-message at level 3 is emitted containing "[cli]" and the operation name

### Requirement: Three-tier rename for module backend
When `mtp-backend-type` is `'module`, `mtp-backend-rename-file` SHALL attempt rename in three tiers: (1) `mtp-module-move` (MoveObject), (2) `mtp-module-rename` (SetObjectPropValue) for same-directory renames, (3) copy+delete fallback. Each tier attempt SHALL be logged via `tramp-message` at verbosity 3.

#### Scenario: MoveObject succeeds
- **WHEN** `mtp-module-move` succeeds
- **THEN** rename completes and a tramp-message logs "MoveObject succeeded"

#### Scenario: MoveObject fails, SetObjectPropValue succeeds
- **WHEN** `mtp-module-move` signals `file-error` and the rename is same-directory
- **THEN** `mtp-module-rename` is attempted and a tramp-message logs the tier transition

#### Scenario: All native methods fail, copy+delete fallback
- **WHEN** both `mtp-module-move` and `mtp-module-rename` fail
- **THEN** the system falls back to get-file + send-file + delete and logs "fallback to copy+delete"

#### Scenario: CLI rename is always copy+delete
- **WHEN** `mtp-backend-type` is `'cli`
- **THEN** `mtp-backend-rename-file` uses `mtp-backend-rename-file-cli` (copy+delete only)

### Requirement: Backend info diagnostic function
`mtp-backend-info` SHALL return a diagnostic plist. For module backend: `(:type module :libmtp-version VERSION :module-api-version N)`. For CLI backend: `(:type cli :programs (:mtp-detect PATH ...))`.

#### Scenario: Module backend info
- **WHEN** `mtp-backend-type` is `'module` and `mtp-backend-info` is called
- **THEN** it returns a plist with `:type` equal to `'module` and includes `:libmtp-version`

#### Scenario: CLI backend info
- **WHEN** `mtp-backend-type` is `'cli` and `mtp-backend-info` is called
- **THEN** it returns a plist with `:type` equal to `'cli` and includes `:programs` with executable paths

### Requirement: Module-only dispatch functions
mtp-backend.el SHALL expose dispatch functions for module-only operations: `mtp-backend-open`, `mtp-backend-close`, `mtp-backend-list-dir`, `mtp-backend-resolve-path`. In CLI mode these SHALL return nil or be no-ops.

#### Scenario: Open returns handle in module mode
- **WHEN** `mtp-backend-type` is `'module` and `mtp-backend-open` is called with bus and devnum
- **THEN** it returns a device handle (user-ptr)

#### Scenario: Open returns nil in CLI mode
- **WHEN** `mtp-backend-type` is `'cli` and `mtp-backend-open` is called
- **THEN** it returns nil

#### Scenario: Close is no-op in CLI mode
- **WHEN** `mtp-backend-type` is `'cli` and `mtp-backend-close` is called
- **THEN** it does nothing and returns nil

### Requirement: Relaxed dependency check
The package SHALL load successfully when EITHER the module OR CLI tools are available. It SHALL fail with an actionable error only when NEITHER is available.

#### Scenario: Module available, no CLI tools
- **WHEN** mtp-module is loadable but mtp-detect is not on PATH
- **THEN** `mtp-backend-type` is `'module` and the package loads without error

#### Scenario: CLI tools available, no module
- **WHEN** mtp-module is not loadable but mtp-detect is on PATH
- **THEN** `mtp-backend-type` is `'cli` and the package loads without error

#### Scenario: Neither available
- **WHEN** mtp-module is not loadable AND mtp-detect is not on PATH
- **THEN** loading signals an error with an actionable message

### Requirement: Existing CLI tests pass unchanged
All existing ERT tests that call `mtp-backend-*` functions SHALL continue to pass without modification. The dispatch layer routes them to the CLI implementation transparently.

#### Scenario: Parse detect test still works
- **WHEN** the existing `mtp-test-parse-detect-single-device` test runs
- **THEN** it passes because `mtp-backend-detect` dispatches to `mtp-backend-detect-cli`

#### Scenario: All backend tests pass
- **WHEN** `make test` is run
- **THEN** all existing tests in the `^mtp-test-` pattern pass
