## Why

`(require 'mtp)` currently loads without verifying that the `libmtp` CLI tools are installed. When a user tries to access an MTP device without `mtp-detect` on their PATH, the failure occurs deep in a subprocess call with an unhelpful error. FR-016 requires fail-fast at load time with actionable installation instructions.

## What Changes

- Add a load-time dependency check in `mtp-backend.el` that calls `executable-find` on `mtp-detect-program`
- Signal an error with a message including the missing program name and `brew install libmtp` instruction when the program is not found
- The error must propagate through the `(require 'mtp)` chain so the package fails to load
- Add ERT tests mocking `executable-find` to verify both the failure and success paths

## Capabilities

### New Capabilities

- `dependency-check`: Load-time verification that required libmtp CLI programs are available on the system PATH, with actionable error messages when missing

### Modified Capabilities

## Impact

- **mtp-backend.el**: Add dependency check before `(provide 'mtp-backend)` so the require chain halts on failure
- **test/mtp-test.el**: Add ERT tests using `cl-letf` to mock `executable-find`
- **User experience**: Users without libmtp installed get a clear error message with install instructions instead of a cryptic subprocess failure later
- **Reqs**: FR-016, NFR-008
