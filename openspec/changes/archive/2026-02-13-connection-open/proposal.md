## Why

The MTP Tramp method is registered and handler stubs are in place (TASK-003/005), and the object tree/path index infrastructure exists (TASK-006a), but there is no connection lifecycle implementation. Without `mtp-tramp-maybe-open-connection`, accessing any `/mtp::/` path fails silently — no device detection, no cache population, no Tramp connection buffer. This is the critical bridge function that makes the entire package functional.

## What Changes

- Implement `mtp-tramp-maybe-open-connection` in `mtp-tramp.el` following SPEC Section 5.12's 12-step flow: check existing connection, detect devices, resolve host, auto-register unknown devices, fetch file listing, build cache, create dummy process, set connection properties
- Implement `mtp-device-register` in `mtp.el` for auto-registering unknown devices into `mtp-known-devices` with name uniqueness handling (SPEC Section 5.6)
- Handle `non-essential` binding to avoid triggering full connections during completion contexts
- Add ERT tests mocking `mtp-backend-detect` and `mtp-backend-list-files` for: single device auto-detect, no devices error, named host resolution, dummy process lifecycle

## Capabilities

### New Capabilities
- `connection-open`: Tramp connection lifecycle management — device detection, host resolution, cache population, dummy process creation, and auto-registration of unknown devices

### Modified Capabilities

## Impact

- **mtp-tramp.el**: New function `mtp-tramp-maybe-open-connection` (largest single function in the package); touches Tramp connection properties, connection buffer, dummy process management
- **mtp.el**: New function `mtp-device-register` for auto-registering devices; modifies `mtp-known-devices` defcustom at runtime via `customize-save-variable`
- **test/mtp-test.el**: New ERT tests mocking backend functions at the `mtp-backend-detect` / `mtp-backend-list-files` boundary
- **Dependencies**: Requires all TASK-003 (backend parsing), TASK-005 (Tramp registration), TASK-006a (tree/index building) to be complete
- **Unlocks**: TASK-008 through TASK-015 (every file operation handler depends on an open connection)
