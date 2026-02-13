## Context

mtp.el is a new Emacs Lisp package with no existing code. The SPEC.md defines a three-file architecture (`mtp.el`, `mtp-tramp.el`, `mtp-backend.el`) with a specific build system, dev isolation pattern, and CI configuration. This scaffolding task creates the repository structure that all 23 subsequent tasks build upon. The package targets Emacs 28.1+ and uses libmtp CLI tools on macOS.

Constraints from SPEC.md:
- No comments in source code
- `mtp-` prefix for all public symbols
- All `defcustom` variables live in `mtp.el` only
- `--init-directory=$(CURDIR)/dev` isolation for all make targets
- GPL-3.0-or-later license
- Forgejo Actions CI with silex/emacs containers

## Goals / Non-Goals

**Goals:**
- Every file listed in SPEC.md Section 11.4 exists (excluding docs/ which already exists and test fixture files which are captured in TASK-003/004)
- `make compile` succeeds with zero warnings on the scaffolded files
- `make lint` passes (package-lint + checkdoc)
- `(require 'mtp)` loads without error in batch mode
- The require chain works: `mtp.el` requires `mtp-tramp.el` requires `mtp-backend.el`

**Non-Goals:**
- No functional behavior (no parsing, no Tramp registration, no commands)
- No test cases (test file is a skeleton only)
- No fixture data capture (deferred to TASK-003/004)
- No dependency check on load (deferred to TASK-002)

## Decisions

### Package header structure

`mtp.el` is the main package file with the full header block: `Package-Requires`, version, author, URL, keywords (`comm files hardware`), and Commentary section. `mtp-tramp.el` and `mtp-backend.el` get minimal headers (no `Package-Requires`, no Commentary) since MELPA only reads the main file's header. Each file ends with `(provide 'mtp-*)` and a file-local-variables line.

Alternative: single-file package. Rejected because the three-file split is a core architectural decision from SPEC.md Section 2.2, isolating CLI parsing fragility behind the backend abstraction.

### Require chain direction

`mtp.el` requires `mtp-tramp`, which requires `mtp-backend`. This follows the dependency direction in SPEC.md Section 2.2. At scaffolding time, the require statements are present but the downstream files contain only their `provide` form and defcustom/defgroup declarations.

Alternative: lazy loading via `autoload`. Rejected for MVP simplicity; the three files are small and load time is negligible.

### Defcustom placement

All `defcustom` variables are declared in `mtp.el` per SPEC.md Section 11.5. The program name variables (`mtp-detect-program`, etc.) are referenced by `mtp-backend.el` at runtime, which works because `mtp.el` is loaded first in the require chain. The variables use `:type 'string` for program names and structured types for `mtp-known-devices` and `mtp-default-bookmarks` per SPEC.md Section 5.2.

### Dev isolation via --init-directory

The Makefile uses `--init-directory=$(CURDIR)/dev` for all targets. `dev/init.el` disables startup messages, adds the project root to `load-path`, and requires the package. This ensures `make test` produces identical results regardless of user config.

Alternative: `--quick --directory .` flags. Rejected because `--init-directory` provides stronger isolation (no `~/.emacs.d` loading at all) and matches the pattern proven in the author's quake-frame.el project.

### dev/run-lint.el approach

`dev/run-lint.el` installs `package-lint` from GNU ELPA at batch time (if not already installed), then runs `package-lint-batch-and-exit` on the three source files. This avoids requiring package-lint as a development dependency in the user's Emacs.

### CI matrix

Forgejo Actions with `silex/emacs` containers testing against 28.2, 29.4, 30.2. Three jobs: compile (matrix), lint (30.2 only since package-lint behavior is version-independent), test (matrix). The CI config uses `git clone` + `git checkout` instead of a Forgejo checkout action for portability.

### COPYING file

Full GPL-3.0-or-later license text. Required by SPEC.md (NFR-013) and expected by MELPA.

## Risks / Trade-offs

[Package-lint may flag missing autoload cookies] The scaffolded files have no interactive commands yet, so no autoload cookies. Package-lint should not flag this since the functions simply do not exist yet. If it does, stub `;;;###autoload` comments will be added as commands are introduced in later tasks.

[Byte-compilation warnings from empty files] Files with only `require`/`provide` and `defcustom` declarations should compile cleanly. If byte-compile-error-on-warn triggers on unused requires, the requires can be wrapped in `(eval-when-compile ...)` or deferred until the requiring functions exist.

[dev/run-lint.el package installation in CI] The lint runner installs `package-lint` from GNU ELPA on each CI run. This adds network dependency. Mitigation: the silex/emacs images may cache ELPA packages; if not, installation is fast (single small package).
