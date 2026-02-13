## Context

The MTP Tramp method is registered (TASK-005) with a complete handler alist of 55+ entries, but every custom handler is a stub returning `(ignore ...)`. The backend layer (TASK-003) can detect devices and list files. The object tree/path index infrastructure (TASK-006a) builds in-memory hash tables from flat object lists. The missing piece is the connection lifecycle function that wires these layers together.

Tramp expects a "connection" abstraction: a live process in a connection buffer. ADB achieves this by spawning an interactive shell via `start-process`. MTP has no persistent session — each CLI invocation (`mtp-detect`, `mtp-files`, `mtp-getfile`) is a standalone `call-process`. The connection function must satisfy Tramp's expectations (live process, connection buffer, connection properties) using a dummy pipe process that represents "device is cached and ready."

Reference implementation: `tramp-adb-maybe-open-connection` in `tramp-adb.el` (line 1089).

## Goals / Non-Goals

**Goals:**
- Implement `mtp-tramp-maybe-open-connection` so that accessing any `/mtp::/` path triggers device detection, cache population, and connection setup
- Support empty host auto-detection (single device) and named host resolution
- Auto-register unknown devices in `mtp-known-devices` with collision-safe naming
- Create a dummy process satisfying Tramp's `process-live-p` checks
- Handle `non-essential` binding to avoid connection during tab-completion probes
- Enable all downstream handlers (TASK-008 through TASK-015) to call `mtp-tramp-maybe-open-connection` and then read from connection properties

**Non-Goals:**
- Multi-device concurrent connections (single device per Tramp path is sufficient)
- Persistent on-disk cache (cache lives only in Tramp connection properties)
- FUSE/simple-mtpfs fallback (deferred to future work)
- Reconnection/retry logic beyond Tramp's built-in cleanup mechanisms
- Progress reporting for detection/listing (deferred to later polish)

## Decisions

### D1: Dummy process via `make-pipe-process` (not `start-process`)

MTP has no interactive session to keep alive. `tramp-adb.el` uses `start-process` to spawn an ADB shell, but we have no equivalent. Instead, create a pipe process with `make-pipe-process` that stays alive indefinitely. This satisfies `process-live-p` checks without an actual subprocess.

**Alternative considered**: Using `start-process` with `cat` or `sleep infinity` — rejected because it spawns an unnecessary OS process and complicates cleanup.

**Alternative considered**: Setting a connection property flag instead of a process — rejected because Tramp core code checks `(get-buffer-process buf)` and `(process-live-p p)` in multiple places.

### D2: Non-essential guard via `tramp-connectable-p`

Following `tramp-adb.el` exactly: check `(tramp-connectable-p vec)` at the top and `(throw 'non-essential 'non-essential)` if it returns nil. This prevents tab-completion from triggering a full device scan + file listing.

**Alternative considered**: Checking `non-essential` directly — rejected because `tramp-connectable-p` also handles other Tramp-internal states.

### D3: Host resolution order matches SPEC Section 5.7

1. Empty host + 1 device -> auto-detect, use that device
2. Empty host + N devices -> signal `file-error` listing available device names
3. Non-empty host -> first match `:name` in `mtp-known-devices`, then match raw model/serial of connected devices
4. No match -> signal `file-error` "Device not found: HOST"

This matches `tramp-adb.el`'s pattern of resolving device identity before opening the connection.

### D4: Auto-registration delegates to `mtp-device-register` in `mtp.el`

The connection function in `mtp-tramp.el` calls `mtp-device-register` (defined in `mtp.el`) which handles name generation, uniqueness checking (append `_2`, `_3` for collisions), and `customize-save-variable` persistence. This keeps the Tramp layer focused on connection mechanics.

**Alternative considered**: Inline registration in `mtp-tramp-maybe-open-connection` — rejected because `mtp.el` owns the `mtp-known-devices` defcustom and the naming policy.

### D5: Cache stored as three Tramp connection properties

Per SPEC Section 5.12:
- `"mtp-device"` — device plist from `mtp-backend-detect`
- `"mtp-object-tree"` — hash-table (id -> object plist) from `mtp-tramp-build-object-tree`
- `"mtp-path-index"` — hash-table (path -> id) from `mtp-tramp-build-path-index`
- `"mtp-root-objects"` — list of root object-ids from `mtp-tramp-build-path-index`

Using `tramp-set-connection-property` on `vec` so that `tramp-cleanup-connection` automatically clears them on disconnect.

### D6: UID/GID strings set to "mtp"

`tramp-set-connection-property` for `"uid-string"` and `"gid-string"` both set to `"mtp"`. These appear in file attributes. No real user mapping exists on MTP devices.

## Risks / Trade-offs

- **[Slow first access]** Device detection + full file listing can take several seconds on devices with thousands of files. -> Mitigation: This is inherent to MTP's design; future work can add progress reporting via `tramp-message`. The `non-essential` guard prevents completion from triggering this.

- **[Device disconnect during cache build]** If the device disconnects between `mtp-backend-detect` and `mtp-backend-list-files`, the file listing call fails. -> Mitigation: `mtp-backend-list-files` already signals `file-error` on non-zero exit; Tramp propagates this naturally.

- **[`customize-save-variable` in auto-registration]** Writing to the user's custom file during a file operation is a side effect that could surprise users. -> Mitigation: This is the documented SPEC behavior (Section 5.6). The device name is generated deterministically from the model name. Users can customize names later via `M-x customize-variable`.

- **[Pipe process cleanup]** The dummy pipe process must be properly cleaned up when Tramp calls `tramp-cleanup-connection`. -> Mitigation: Tramp's cleanup infrastructure handles process deletion for the connection buffer automatically. Setting the process sentinel follows `tramp-adb.el` patterns.

- **[Name collision on multi-device]** Two devices with identical model names get `_2` suffixes. -> Mitigation: Uniqueness check walks existing `mtp-known-devices` entries. Deterministic suffix generation.
