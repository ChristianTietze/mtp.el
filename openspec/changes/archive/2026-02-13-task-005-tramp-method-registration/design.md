## Context

mtp-tramp.el currently has only its package header, `(require 'tramp)`, `(require 'mtp-backend)`, and `(provide 'mtp-tramp)`. No Tramp method is registered, so Emacs does not recognize `/mtp:DEVICE:/path` file names. This task establishes the Tramp integration foundation that all file operation handlers (TASK-006+) will build upon.

The reference implementation is `tramp-adb.el` which registers the `"adb"` method with the same pattern: `tramp--with-startup` block for deferred registration, a `defconst` handler alist, a `defsubst` predicate, and a handler dispatch function registered via `tramp-register-foreign-file-name-handler`.

A complication: `tramp-gvfs.el` also registers an `"mtp"` method on systems with GVFS. The registration must detect this and fall back to `"mtpfs"` with a warning.

## Goals / Non-Goals

**Goals:**
- Register the MTP Tramp method so `/mtp::/` paths are recognized by Tramp
- Define the full handler alist with all ~55 operations correctly mapped
- Provide the file name predicate and handler dispatch function
- Handle GVFS conflict gracefully with fallback method name
- Establish the method name in a `defconst` so all downstream code references it

**Non-Goals:**
- Implementing any actual file operation handlers (all custom handlers are stubbed as `ignore`)
- Connection opening or device resolution logic
- Completion function that queries real devices (use a placeholder that returns nil)
- FUSE/simple-mtpfs fallback support

## Decisions

**1. Method name stored in a `defconst` determined at load time**

The method name (`"mtp"` or `"mtpfs"`) is determined once at load time by checking `(bound-and-true-p tramp-gvfs-enabled)` and stored in `mtp-tramp-method`. All code references this constant. This follows the `tramp-adb-method` pattern.

Alternative: Always use `"mtp"` and error if GVFS is active. Rejected because the user may still want MTP access on a GVFS system.

**2. Registration via `tramp--with-startup`**

All registration forms (`add-to-list` for `tramp-methods`, `tramp-default-host-alist`, `tramp-set-completion-function`, `tramp-register-foreign-file-name-handler`) are wrapped in `tramp--with-startup` to defer until Tramp is fully loaded. This matches the `tramp-adb.el` pattern exactly.

**3. Handler alist as `defconst`**

The handler alist is a `defconst` following `tramp-adb.el`. All ~55 operations are listed explicitly with mappings to:
- Custom `mtp-tramp-handle-*` functions (stubbed as `ignore` via `defalias` or defined as functions returning nil/ignore) for the 15 operations that will get real implementations
- `tramp-handle-*` for the ~33 operations that use Tramp's default implementation
- `ignore` for the ~17 unsupported operations (processes, ACLs, SELinux, etc.)

Alternative: Use a sparse alist and rely on `tramp-run-real-handler` for unlisted operations. Rejected because explicit mapping makes the contract clear and matches the reference implementation.

**4. Predicate as `defsubst`**

`mtp-tramp-file-name-p` is defined as `defsubst` (not `defun`) following `tramp-adb.el`. The comment in tramp-adb.el explains this is needed to push the whole code into tramp-loaddefs.el to avoid recursive autoloading.

**5. Placeholder completion function**

Define `mtp-tramp-completion-function` that returns nil (empty list). Real device-based completion will be implemented in a later task when device discovery is wired up.

**6. Minimal tramp-methods entry**

The `tramp-methods` entry for MTP is minimal — no login program, no tmpdir, no default port. MTP does not use shell sessions. This differs from `tramp-adb.el` which configures shell login. The method entry just establishes the method name.

## Risks / Trade-offs

**[Risk] GVFS detection timing** — `tramp-gvfs-enabled` may not be set when mtp-tramp.el is loaded if tramp-gvfs.el hasn't been loaded yet. Mitigation: `tramp--with-startup` defers registration to after Tramp is fully initialized, and `bound-and-true-p` safely handles the unbound case.

**[Risk] Handler alist completeness** — Missing an operation from the alist could cause Emacs to fall through to `tramp-run-real-handler` which may behave unexpectedly. Mitigation: The alist is defined exhaustively from SPEC.md Section 5.9 plus the `tramp-adb.el` reference, and `tramp-run-real-handler` is the fallback in the dispatch function for any unlisted operations.

**[Risk] Stubbed custom handlers returning ignore** — Operations like `file-exists-p` stubbed as `ignore` will return nil, which is semantically "file does not exist." This is acceptable for the registration task since no real file access is expected until handlers are implemented. Mitigation: Tests in later tasks will validate real behavior.
