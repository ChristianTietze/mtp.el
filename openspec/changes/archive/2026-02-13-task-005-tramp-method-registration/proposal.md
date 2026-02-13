## Why

Tramp integration requires method registration before any MTP file operations can work. Without registering the `"mtp"` method in `tramp-methods` and setting up the file name handler dispatch, Emacs cannot recognize `/mtp:DEVICE:/path` file names or route operations to MTP handlers. This is the foundation that all subsequent Tramp file operation handlers (TASK-006 onward) depend on.

## What Changes

- Register `"mtp"` (or `"mtpfs"` if GVFS is active) as a Tramp method in `tramp-methods` with deferred startup via `tramp--with-startup`
- Add default empty host to `tramp-default-host-alist` for the method
- Register a completion function via `tramp-set-completion-function`
- Define `mtp-tramp-file-name-p` predicate to identify MTP file names
- Define `mtp-tramp-file-name-handler` dispatch function to route operations through the handler alist
- Register predicate + handler via `tramp-register-foreign-file-name-handler`
- Define the full `mtp-tramp-file-name-handler-alist` with all ~55 operations: 15 custom `mtp-tramp-handle-*` stubs (initially `ignore`), ~33 `tramp-handle-*` defaults, and ~17 `ignore` entries per SPEC.md Section 5.9
- Add ERT tests verifying method registration and file name predicate

## Capabilities

### New Capabilities
- `tramp-method-registration`: Tramp method registration, file name predicate, handler dispatch, and full handler alist definition

### Modified Capabilities

## Impact

- **mtp-tramp.el**: Major additions — method constant, registration forms, handler alist, predicate, dispatch function
- **test/mtp-test.el**: New test cases for method registration and predicate matching
- **Tramp integration**: After this change, `(tramp-dissect-file-name "/mtp::/")` will return a valid vector; all handler operations are wired but stubbed
- **GVFS conflict**: Conditional registration avoids conflict with `tramp-gvfs.el` on systems where GVFS claims the `"mtp"` method name
