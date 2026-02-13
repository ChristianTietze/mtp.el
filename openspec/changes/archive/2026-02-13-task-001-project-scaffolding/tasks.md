## 1. Backend File

- [ ] 1.1 Create `mtp-backend.el` with minimal package header, `(require 'cl-lib)`, and `(provide 'mtp-backend)`

## 2. Tramp File

- [ ] 2.1 Create `mtp-tramp.el` with minimal package header, `(require 'tramp)`, `(require 'mtp-backend)`, and `(provide 'mtp-tramp)`

## 3. Main Package File

- [ ] 3.1 Create `mtp.el` with full package header: `Package-Requires: ((emacs "28.1"))`, version `0.1.0`, URL, keywords `(comm files hardware)`, Commentary section, `(require 'mtp-tramp)`, and `(provide 'mtp)`
- [ ] 3.2 Define `mtp` customization group under `files` and `tramp` with prefix `"mtp-"`
- [ ] 3.3 Define `defcustom` variables for all six program names: `mtp-detect-program`, `mtp-files-program`, `mtp-getfile-program`, `mtp-sendfile-program`, `mtp-delfile-program`, `mtp-newfolder-program` with string type and correct defaults
- [ ] 3.4 Define `defcustom mtp-known-devices` with alist type (serial -> plist with `:name` and `:bookmarks`)
- [ ] 3.5 Define `defcustom mtp-default-bookmarks` with Supernote default entries (Documents, Notes, Exports, Inbox, Templates, Screenshots)
- [ ] 3.6 Define `defcustom mtp-default-device` as string-or-nil with default `nil`

## 4. Dev Isolation

- [ ] 4.1 Create `dev/init.el`: set `inhibit-startup-message` to t, add project root to `load-path` via `expand-file-name` relative to `user-emacs-directory`, require `mtp`
- [ ] 4.2 Create `dev/run-lint.el`: initialize package archives (GNU ELPA), install `package-lint` if not available, run `package-lint-batch-and-exit` on the three source files

## 5. Test Skeleton

- [ ] 5.1 Create `test/mtp-test.el` with ERT header, `(require 'ert)`, `(require 'mtp)`, and no test definitions
- [ ] 5.2 Create `test/fixtures/` directory with a `.gitkeep` file

## 6. Build System

- [ ] 6.1 Create `Makefile` with variables `EMACS`, `INIT_DIR`, `BATCH`, `SRCS`, `TESTS` and targets: `all`, `compile`, `lint` (lint-package + lint-checkdoc), `test`, `test-integ`, `clean` per SPEC.md Section 7.3

## 7. License and CI

- [ ] 7.1 Create `COPYING` with full GPL-3.0-or-later license text
- [ ] 7.2 Create `.forgejo/workflows/ci.yml` with compile (matrix 28.2/29.4/30.2), lint (30.2 only), and test (matrix 28.2/29.4/30.2) jobs using `silex/emacs` containers per SPEC.md Section 7.2

## 8. Validation

- [ ] 8.1 Run `make compile` and verify zero exit code with no warnings
- [ ] 8.2 Run `make lint` and verify zero exit code
- [ ] 8.3 Run `make all` and verify all targets pass
