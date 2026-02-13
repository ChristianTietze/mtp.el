## ADDED Requirements

### Requirement: Load-time dependency check signals error when mtp-detect is missing
The system SHALL check that the program specified by `mtp-detect-program` is available via `executable-find` during the `(require 'mtp)` load sequence. If the program is not found, the system SHALL signal an `error` with the message: `"mtp.el: required program '%s' not found. Install with: brew install libmtp"` where `%s` is the value of `mtp-detect-program`. The `(require 'mtp)` call MUST fail (not return successfully) when this error is signaled.

#### Scenario: mtp-detect is not installed
- **WHEN** `executable-find` returns nil for the value of `mtp-detect-program`
- **THEN** `mtp-backend-check-dependencies` signals an error matching `"mtp.el: required program 'mtp-detect' not found. Install with: brew install libmtp"`

#### Scenario: mtp-detect is not installed and program name is customized
- **WHEN** `mtp-detect-program` is set to `"my-custom-mtp-detect"` and `executable-find` returns nil for that value
- **THEN** the error message includes `"my-custom-mtp-detect"` as the missing program name

### Requirement: Load-time dependency check succeeds when mtp-detect is present
The system SHALL allow `(require 'mtp)` to complete successfully when `executable-find` finds the program specified by `mtp-detect-program`.

#### Scenario: mtp-detect is installed
- **WHEN** `executable-find` returns a non-nil path for the value of `mtp-detect-program`
- **THEN** `mtp-backend-check-dependencies` returns without signaling an error and the require chain completes

### Requirement: Dependency check function accepts program name argument
`mtp-backend-check-dependencies` SHALL accept a program name string argument rather than reading the defcustom directly. This allows the function to be defined in `mtp-backend.el` and called from `mtp.el` after the defcustom is bound.

#### Scenario: Function is called with explicit program name
- **WHEN** `mtp-backend-check-dependencies` is called with `"mtp-detect"` as the argument
- **THEN** it checks `executable-find` for `"mtp-detect"` specifically
