## Context

mtp.el depends on `libmtp` CLI tools (`mtp-detect`, `mtp-files`, etc.) installed via `brew install libmtp`. Currently, `mtp-backend.el` loads without verifying these tools exist. When a user without libmtp tries to use the package, the failure surfaces as a cryptic subprocess error deep in a Tramp handler.

The require chain is: `mtp.el` -> `mtp-tramp.el` -> `mtp-backend.el`. The `mtp-detect-program` defcustom is defined in `mtp.el`, which loads after `mtp-backend.el` in the chain. This ordering constraint affects where and how the check can run.

## Goals / Non-Goals

**Goals:**

- Fail fast at load time when `mtp-detect` is not on PATH
- Provide an actionable error message with the exact install command
- Ensure `(require 'mtp)` does not succeed when the dependency is missing
- Tests cover both the failure path (program missing) and success path (program present)

**Non-Goals:**

- Checking all six libmtp programs at load time (only `mtp-detect` is checked as the sentinel; the others come from the same package)
- Version checking of libmtp
- Runtime re-checking after initial load
- Supporting non-Homebrew installation methods in the error message

## Decisions

**D1: Check placement -- after `(provide 'mtp-backend)` is NOT viable; use a function called from mtp.el**

The dependency check must prevent the require chain from completing. Since `mtp-detect-program` is a defcustom defined in `mtp.el` (which requires `mtp-tramp.el` which requires `mtp-backend.el`), the variable is not yet bound when `mtp-backend.el` loads. Two approaches:

- *Option A*: Hardcode `"mtp-detect"` in `mtp-backend.el` and check before `(provide 'mtp-backend)`. Simple but duplicates the program name and ignores user customization.
- *Option B*: Define a `mtp-backend-check-dependencies` function in `mtp-backend.el` that accepts a program name argument. Call it from `mtp.el` after the defcustom is defined but before `(provide 'mtp)`. This respects customization and keeps the check in the backend layer.

**Decision**: Option B. The function lives in `mtp-backend.el`; it is called from `mtp.el` with `mtp-detect-program` as the argument. The error signals before `(provide 'mtp)` completes, so the require chain fails.

**D2: Error type -- `error` not `user-error`**

`user-error` does not propagate through `require`. A plain `error` signal halts the require chain and displays the message in batch mode. This matches how other Emacs packages handle missing system dependencies at load time.

**D3: Test strategy -- `cl-letf` mock of `executable-find`**

ERT tests use `cl-letf` to temporarily override `executable-find`. The test for the missing-program case calls the check function directly and verifies the error is signaled with the correct message via `should-error`. The test for the success case verifies no error is signaled. Tests do not need to re-require the package; they test the check function directly.

## Risks / Trade-offs

**[Risk] User customizes `mtp-detect-program` after load** -> The check runs once at load time. If the user changes the program path after loading, the check is not re-run. This is acceptable because customization typically happens in init files before `(require 'mtp)`.

**[Risk] Hardcoded `brew install libmtp` is macOS-specific** -> The error message references Homebrew. On Linux, the install command differs (`apt install libmtp-dev`, etc.). Mitigation: the SPEC targets macOS as the primary platform. A future enhancement could detect the OS and adjust the message.

**[Trade-off] Only checking `mtp-detect` not all six programs** -> If `mtp-detect` exists but other tools are missing (broken partial install), the load succeeds but operations fail later. This is unlikely since all tools come from one package. Checking all six at load time adds startup cost for negligible benefit.
