# module-scaffolding Specification

## Purpose
TBD - created by archiving change module-c-scaffolding-init. Update Purpose after archive.

## Requirements

### Requirement: Module loads into Emacs
The compiled dynamic module (`mtp-module.dylib` on macOS, `mtp-module.so` on Linux) SHALL load into Emacs via `module-load` without error and SHALL provide the `mtp-module` feature.

#### Scenario: Successful module load
- **WHEN** `(module-load "mtp-module.dylib")` is called (or `.so` on Linux)
- **THEN** the function returns `t` and `(featurep 'mtp-module)` returns `t`

#### Scenario: Feature available via require
- **WHEN** `(require 'mtp-module)` is called with the module in `load-path`
- **THEN** the module loads and the symbol `mtp-module-init` is bound as a function

### Requirement: GPL compatibility declaration
The module source SHALL include the `GPL_COMPATIBLE` symbol declaration required by Emacs for loading dynamic modules without prompting.

#### Scenario: No GPL prompt on load
- **WHEN** the module is loaded via `module-load`
- **THEN** Emacs does not prompt about GPL compatibility

### Requirement: mtp-module-init calls LIBMTP_Init
The function `mtp-module-init` SHALL call `LIBMTP_Init()` and return `t`. It SHALL be safe to call multiple times (idempotent).

#### Scenario: First initialization
- **WHEN** `(mtp-module-init)` is called
- **THEN** it returns `t`

#### Scenario: Repeated initialization
- **WHEN** `(mtp-module-init)` is called a second time
- **THEN** it returns `t` without error

### Requirement: mtp-module-version returns libmtp version string
The function `mtp-module-version` SHALL return the `LIBMTP_VERSION_STRING` compile-time constant as an Emacs string.

#### Scenario: Version string returned
- **WHEN** `(mtp-module-version)` is called
- **THEN** it returns a non-empty string (e.g., `"1.1.22"`)

### Requirement: mtp-module-backend-info returns diagnostic plist
The function `mtp-module-backend-info` SHALL return a plist with keys `:libmtp-version` (string) and `:module-api-version` (integer).

#### Scenario: Backend info plist structure
- **WHEN** `(mtp-module-backend-info)` is called
- **THEN** it returns a plist where `(plist-get result :libmtp-version)` is a non-empty string and `(plist-get result :module-api-version)` is the integer `1`

### Requirement: make module compiles conditionally
The `make module` target SHALL compile `mtp-module.c` when `pkg-config --exists libmtp` succeeds, printing the linked libmtp version and module suffix. When libmtp is not available, it SHALL print a skip message and exit with status 0.

#### Scenario: Successful compilation
- **WHEN** `make module` is run on a system with libmtp installed
- **THEN** the module compiles without warnings, prints the linked libmtp version, and produces `mtp-module.dylib` (or `.so`)

#### Scenario: Graceful skip without libmtp
- **WHEN** `make module` is run on a system without libmtp
- **THEN** it prints "libmtp not found" (or similar), does not attempt compilation, and exits with status 0

### Requirement: make check-module loads and verifies
The `make check-module` target SHALL load the compiled module in batch Emacs and call `mtp-module-backend-info`, printing the result.

#### Scenario: Module verification
- **WHEN** `make check-module` is run after successful `make module`
- **THEN** it loads the module and prints the backend info plist

### Requirement: Compiled artifacts ignored by git
The `.gitignore` file SHALL include entries for `*.dylib` and `*.so` to prevent compiled module artifacts from being committed.

#### Scenario: Gitignore entries present
- **WHEN** a `.dylib` or `.so` file exists in the project root
- **THEN** `git status` does not show it as untracked
