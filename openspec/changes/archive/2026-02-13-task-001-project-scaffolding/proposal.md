## Why

The mtp.el project needs its initial repository structure before any functional code can be implemented. Without the scaffolding -- package headers, require chains, Makefile, dev isolation, CI config -- there is no way to compile, lint, test, or iterate on subsequent tasks. This is the foundation that every other task depends on.

## What Changes

- Create three source files (`mtp.el`, `mtp-tramp.el`, `mtp-backend.el`) with package headers, `require` statements, and `provide` forms
- Create `mtp.el` customization group (`mtp` under `files` and `tramp`) with all `defcustom` variables: program names, `mtp-known-devices`, `mtp-default-bookmarks`, `mtp-default-device`
- Create `test/mtp-test.el` with ERT skeleton and `test/fixtures/` directory
- Create `dev/init.el` (minimal: disable startup, add project root to `load-path`, require `mtp`)
- Create `dev/run-lint.el` (package-lint runner)
- Create `Makefile` with `compile`, `lint`, `test`, `test-integ`, `clean` targets using `--init-directory=$(CURDIR)/dev`
- Create `COPYING` with GPL-3.0-or-later license text
- Create `.forgejo/workflows/ci.yml` with Forgejo Actions matrix across Emacs 28.2, 29.4, 30.2

## Capabilities

### New Capabilities
- `project-scaffolding`: Repository structure, package headers, build system, dev isolation, and CI configuration for the mtp.el package

### Modified Capabilities

## Impact

- All files listed in SPEC.md Section 11.4 will be created (except docs/ which already exists)
- No functional behavior introduced -- this is pure scaffolding
- `make compile`, `make lint`, and `(require 'mtp)` must succeed after this change
- Establishes the build/test/lint pipeline that gates all subsequent tasks
