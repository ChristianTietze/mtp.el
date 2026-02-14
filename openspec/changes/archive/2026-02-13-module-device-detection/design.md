## Context

The mtp-module.c dynamic module (TASK-025) currently compiles, loads into Emacs, links against libmtp, and exposes three diagnostic functions (`mtp-module-init`, `mtp-module-version`, `mtp-module-backend-info`). The module has no device interaction capabilities yet.

The CLI backend discovers devices via `call-process` on `mtp-detect`, which opens and closes a USB session per invocation. The module backend needs persistent connections via `user-ptr` handles so that subsequent operations (directory listing, file transfer) reuse the same session without re-enumerating USB devices each time.

libmtp's C API provides `LIBMTP_Detect_Raw_Devices` for enumeration, `LIBMTP_Open_Raw_Device_Uncached` for connecting without a full metadata fetch, and `LIBMTP_Release_Device` for cleanup. The uncached mode is preferred (DA-09) since the module queries per-directory on demand.

## Goals / Non-Goals

**Goals:**
- Expose device detection returning raw libmtp fields (manufacturer, model, serial, bus, devnum, vendor-id, product-id) — a subset of the CLI backend's enriched plist which also includes storage-id, storage-total, storage-free
- Provide open/close lifecycle with `user-ptr` handles and GC finalizers for safe resource cleanup
- Enable handle validity checking so the Tramp layer can detect stale connections
- Enumerate storage volumes on open devices for storage-id resolution via separate `mtp-module-storage-info` call
- Allow debug level control for troubleshooting USB/MTP issues

**Non-Goals:**
- File operations (listing, get, send, delete, mkdir, move, rename) — those are TASK-027 through TASK-029
- Backend dispatch integration (`mtp-backend.el` calling module functions) — that is TASK-030
- Tramp handler wiring — that is TASK-031

## Decisions

**D1: Wrapper struct for user-ptr instead of raw LIBMTP_mtpdevice_t pointer**

The `user-ptr` finalizer receives a `void*`. We wrap the libmtp device pointer in a small struct (`mtp_device_handle`) containing the pointer and a null flag. This allows `mtp-module-close` to nullify the pointer while the `user-ptr` remains valid (not double-freed), and lets `mtp-module-handle-alive-p` check the inner pointer without dereferencing freed memory.

Alternative: Store the raw `LIBMTP_mtpdevice_t*` directly in `user-ptr`. Rejected because after `LIBMTP_Release_Device`, the pointer is dangling — no way to distinguish "closed" from "live" without an extra flag, and the GC finalizer would double-free.

**D2: Detect re-enumerates on every call (no caching in C)**

`mtp-module-detect` always calls `LIBMTP_Detect_Raw_Devices` fresh. Device presence is transient (USB hotplug), so caching in C would be stale. The Elisp layer can cache if needed.

**D3: Open by bus/devnum matching**

`mtp-module-open` re-calls `LIBMTP_Detect_Raw_Devices`, iterates the result to find the device matching the given bus+devnum, then opens that specific raw device. This avoids storing raw device arrays across calls and handles the case where device enumeration order changes between detect and open.

Alternative: Accept an index into the detect results. Rejected because indices are fragile if a device is plugged/unplugged between calls.

**D4: Error handling via LIBMTP_Get_Errorstack**

All libmtp calls that can fail check their return value. On failure, the module calls `LIBMTP_Get_Errorstack(dev)`, concatenates error messages, signals `file-error` with identifying context (bus/devnum, function name), then calls `LIBMTP_Clear_Errorstack(dev)`. For functions without a device handle (like detect), error information comes from the return code.

**D5: Debug level as a simple setter (not a defcustom in C)**

`mtp-module-debug-level` is a C function taking an integer 0-9 and calling `LIBMTP_Set_Debug(level)`. The Elisp layer (`mtp-backend.el` or `mtp.el`) can wrap this in a `defcustom` with a `:set` function later.

## Risks / Trade-offs

- **Risk**: `LIBMTP_Open_Raw_Device_Uncached` may behave differently on some Android devices that expect cached mode. **Mitigation**: DA-09 documents this; can switch to `LIBMTP_Open_Raw_Device` if needed. The wrapper struct means only the open call changes.
- **Risk**: GC finalizer runs at unpredictable times, potentially during USB operations. **Mitigation**: The finalizer only fires for unreferenced handles. Active handles are held as Tramp connection properties, preventing GC. The wrapper struct's null check prevents double-release.
- **Risk**: `LIBMTP_Detect_Raw_Devices` may hang if a device is in a bad USB state. **Mitigation**: This is inherent to libmtp; the CLI backend has the same issue. No mitigation beyond user documentation.
- **Trade-off**: Re-enumerating raw devices in `mtp-module-open` adds a second USB scan. Acceptable because device open is infrequent (once per connection), and it avoids storing stale raw device arrays.
