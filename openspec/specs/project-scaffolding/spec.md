# project-scaffolding Specification

## Purpose
TBD - created by archiving change task-001-project-scaffolding. Update Purpose after archive.
## Requirements
### Requirement: Source files exist with package headers
The project SHALL contain three source files: `mtp.el`, `mtp-tramp.el`, and `mtp-backend.el`. Each file SHALL have a valid Emacs Lisp package header and a `provide` form. `mtp.el` SHALL be the main package file with full header including `Package-Requires: ((emacs "28.1"))`, version, author, URL, keywords (`comm files hardware`), and Commentary section. `mtp-tramp.el` and `mtp-backend.el` SHALL have minimal headers.

#### Scenario: Main package file has full header
- **WHEN** `mtp.el` is opened
- **THEN** it contains `;;; mtp.el ---` header line, `;; Package-Requires: ((emacs "28.1"))`, version, URL, keywords, Commentary section, and `(provide 'mtp)` at the end

#### Scenario: Secondary files have minimal headers
- **WHEN** `mtp-tramp.el` or `mtp-backend.el` is opened
- **THEN** each contains a `;;;` header line, `(provide 'mtp-tramp)` or `(provide 'mtp-backend)` respectively, and no `Package-Requires`

### Requirement: Require chain loads without error
`mtp.el` SHALL require `mtp-tramp`, and `mtp-tramp` SHALL require `mtp-backend`. Loading `mtp` in batch mode SHALL succeed without error.

#### Scenario: Batch require succeeds
- **WHEN** Emacs is started in batch mode with the project root on `load-path`
- **THEN** `(require 'mtp)` completes without error and all three features are present in `features`

### Requirement: Customization group and variables defined
`mtp.el` SHALL define a `mtp` customization group under `files` and `tramp`. It SHALL define `defcustom` variables for: `mtp-detect-program` (default `"mtp-detect"`), `mtp-files-program` (default `"mtp-files"`), `mtp-getfile-program` (default `"mtp-getfile"`), `mtp-sendfile-program` (default `"mtp-sendfile"`), `mtp-delfile-program` (default `"mtp-delfile"`), `mtp-newfolder-program` (default `"mtp-newfolder"`), `mtp-known-devices` (default `nil`), `mtp-default-bookmarks` (with Supernote defaults), and `mtp-default-device` (default `nil`).

#### Scenario: Customization group exists
- **WHEN** `(require 'mtp)` has been evaluated
- **THEN** `(get 'mtp 'custom-group)` returns non-nil

#### Scenario: Program name variables have correct defaults
- **WHEN** `(require 'mtp)` has been evaluated
- **THEN** `mtp-detect-program` equals `"mtp-detect"`, `mtp-files-program` equals `"mtp-files"`, `mtp-getfile-program` equals `"mtp-getfile"`, `mtp-sendfile-program` equals `"mtp-sendfile"`, `mtp-delfile-program` equals `"mtp-delfile"`, `mtp-newfolder-program` equals `"mtp-newfolder"`

#### Scenario: Default bookmarks contain Supernote entries
- **WHEN** `(require 'mtp)` has been evaluated
- **THEN** `mtp-default-bookmarks` is an alist containing entries for Documents, Notes, Exports, Inbox, Templates, and Screenshots with paths `/Document/`, `/Note/`, `/EXPORT/`, `/INBOX/`, `/MyStyle/`, `/SCREENSHOT/`

### Requirement: Test skeleton exists
The project SHALL contain `test/mtp-test.el` with a valid ERT test file header, requiring `ert` and `mtp`, and containing no test definitions yet. The `test/fixtures/` directory SHALL exist.

#### Scenario: Test file loads
- **WHEN** `test/mtp-test.el` is loaded in batch mode
- **THEN** it loads without error

#### Scenario: Fixtures directory exists
- **WHEN** the project is checked out
- **THEN** the directory `test/fixtures/` exists

### Requirement: Dev isolation files exist
The project SHALL contain `dev/init.el` that disables startup messages, adds the project root to `load-path`, and requires `mtp`. The project SHALL contain `dev/run-lint.el` that installs `package-lint` if needed and runs it on the three source files.

#### Scenario: Dev init adds project to load-path
- **WHEN** Emacs is started with `--init-directory=dev`
- **THEN** the project root directory is on `load-path` and `(require 'mtp)` succeeds

#### Scenario: Lint runner executes package-lint
- **WHEN** `make lint` is run
- **THEN** `dev/run-lint.el` installs `package-lint` (if absent) and runs `package-lint-batch-and-exit` on the three source files with zero errors

### Requirement: Makefile has all required targets
The project SHALL contain a `Makefile` with targets: `all` (compile + lint + test), `compile` (byte-compile with `byte-compile-error-on-warn`), `lint` (package-lint + checkdoc), `test` (ERT batch tests), `test-integ` (integration test script), and `clean` (remove `.elc` files). All targets SHALL use `--init-directory=$(CURDIR)/dev`.

#### Scenario: make compile succeeds with zero warnings
- **WHEN** `make compile` is run on the scaffolded files
- **THEN** it exits with code 0 and produces no warnings

#### Scenario: make lint passes
- **WHEN** `make lint` is run on the scaffolded files
- **THEN** it exits with code 0

#### Scenario: make all runs all three checks
- **WHEN** `make all` is run
- **THEN** compile, lint, and test targets all execute and pass

### Requirement: License file exists
The project SHALL contain a `COPYING` file with the full GPL-3.0-or-later license text.

#### Scenario: COPYING contains GPL-3.0
- **WHEN** the file `COPYING` is read
- **THEN** it contains "GNU GENERAL PUBLIC LICENSE" and "Version 3"

### Requirement: CI configuration exists
The project SHALL contain `.forgejo/workflows/ci.yml` with Forgejo Actions configuration. The CI SHALL test compilation and tests across Emacs 28.2, 29.4, and 30.2 using `silex/emacs` container images. Lint SHALL run on Emacs 30.2 only.

#### Scenario: CI config is valid YAML with matrix
- **WHEN** `.forgejo/workflows/ci.yml` is parsed
- **THEN** it defines compile and test jobs with matrix strategy across emacs versions `28.2-ci`, `29.4-ci`, `30.2-ci`, and a lint job on `30.2-ci`

### Requirement: No source code comments
Source files SHALL NOT contain any comments beyond the required package header lines and the `;;; filename ends here` footer. No inline comments, no block comments explaining code.

#### Scenario: Source files have no code comments
- **WHEN** `mtp.el`, `mtp-tramp.el`, and `mtp-backend.el` are examined
- **THEN** the only lines starting with `;;` are package header fields, the Commentary section boundaries, and the file footer line

