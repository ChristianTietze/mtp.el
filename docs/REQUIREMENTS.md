# Requirements Document: mtp.el

**Version:** 1.0
**Date:** 2025-07-15
**Author:** Requirements Analyst (AI-Assisted)
**Status:** Draft
**Stakeholder(s):** Package author / maintainer

---

## 1. Executive Summary

mtp.el is an Emacs Lisp package that provides transparent access to MTP (Media Transfer Protocol) devices from Emacs, targeting macOS where Tramp's built-in GVFS-based MTP support is unavailable. It integrates with Tramp so users can browse, open, copy, and manage files on MTP devices (Android phones, Supernote tablets, and other MTP responders) using standard Emacs workflows: Dired, `find-file`, `copy-file`, and tab completion. The package uses `libmtp` CLI tools as its backend and is designed for distribution via MELPA and Codeberg.

---

## 2. Business Context

### 2.1 Problem Statement

macOS has no native MTP filesystem support. Emacs's built-in MTP integration (`tramp-gvfs.el`) requires GVFS and D-Bus, which are Linux-only (GNOME desktop). macOS Emacs users have no way to access MTP device files through standard Emacs file operations. Linux users running non-GNOME desktops (tiling window managers, etc.) face the same gap.

### 2.2 Business Objectives

- Provide a seamless, Emacs-native file management experience for MTP devices on macOS.
- Enable standard Emacs workflows (Dired, `C-x C-f`, `copy-file`) against MTP device paths.
- Eliminate the need for external GUI applications (OpenMTP, Android File Transfer) for routine file operations.
- Publish as a quality open-source package suitable for MELPA distribution.

### 2.3 Success Criteria

- A user can plug in an MTP device, type `C-x C-f /mtp::/` with tab completion, and browse/copy files in Dired without any prior configuration beyond `brew install libmtp`.
- The package works reliably with at least two distinct MTP device types (Supernote tablet, Android phone).
- Clean, informative error handling for all failure modes (missing tools, disconnection, multi-device ambiguity).
- Accepted into MELPA.

### 2.4 Background & Current State

- No standalone Emacs MTP package exists (confirmed via MELPA, ELPA, GitHub, EmacsWiki searches).
- `tramp-gvfs.el` provides MTP support on Linux with GNOME/D-Bus only.
- `tramp-adb.el` (Android Debug Bridge) is the closest architectural analog and serves as the reference implementation.
- `libmtp` (C library + 22 CLI tools) is available on macOS via Homebrew and provides complete MTP initiator functionality.
- The author has `libmtp` installed, an Emacs 30.2 build with dynamic module support, and two test devices (Supernote tablet, Android phone).

---

## 3. Stakeholders & Users

| Role / Persona | Description | Key Needs | Access Level |
|---|---|---|---|
| macOS Emacs user | Primary. Uses Emacs on macOS, connects MTP devices via USB. May use tiling WMs or minimal setups. | Browse and transfer files without leaving Emacs. Minimal setup friction. | Full read/write to device |
| Linux non-GNOME user | Secondary (Phase 2). Runs Emacs on Linux without GVFS/D-Bus (Sway, i3, etc.). | Same as macOS user. Tramp-gvfs.el doesn't work for them. | Full read/write to device |
| Supernote owner | Subset of above. Uses Supernote e-ink tablet. | Quick access to Document/, EXPORT/, Note/ folders. Export collection. | Full read/write to device |
| Package maintainer | The author. | Clean architecture, testability, low maintenance burden. | N/A |

---

## 4. Functional Requirements

### 4.1 Device Detection

**ID:** FR-001
**Description:** Detect all connected MTP devices and return structured device information.
**Trigger:** User invokes `mtp-list-devices`, `mtp-browse`, or accesses a `/mtp:` Tramp path.
**Inputs:** None (scans USB bus).
**Processing / Business Rules:**
- Call `mtp-detect` to enumerate connected MTP devices.
- Parse output to extract: device model, manufacturer, serial number, USB bus location, storage capacity, and free space.
- Return a list of device plists.
**Outputs / Outcomes:** List of connected devices with metadata.
**Acceptance Criteria:**
- [ ] Detects a Supernote tablet connected via USB-C
- [ ] Detects an Android phone connected via USB
- [ ] Detects both devices simultaneously
- [ ] Returns empty list when no devices are connected
- [ ] Handles USB permission errors with a clear message
**Priority:** Must
**Notes:** `mtp-detect` output is verbose and human-readable. Parsing requires regex extraction of key fields.

---

### 4.2 Tramp Method Registration

**ID:** FR-002
**Description:** Register an `"mtp"` Tramp method that routes file operations through the MTP backend.
**Trigger:** Package load.
**Inputs:** None.
**Processing / Business Rules:**
- Check if `tramp-gvfs-enabled` is non-nil.
- If GVFS is NOT active: register as `"mtp"`.
- If GVFS IS active: register as `"mtpfs"` and emit a warning.
- Register file name predicate and handler function.
- Register completion function for device name tab completion.
- Set default host to empty string (auto-detect single device, matching `tramp-adb.el` behavior).
**Outputs / Outcomes:** Tramp recognizes `/mtp:DEVICE:/path` syntax and routes operations to MTP handlers.
**Acceptance Criteria:**
- [ ] `/mtp::/` resolves when exactly one device is connected
- [ ] `/mtp:DEVICE:/` resolves when DEVICE matches a connected device's name, serial, or bus location
- [ ] Tab completion lists connected devices after `/mtp:`
- [ ] Does not conflict with `tramp-gvfs.el` on Linux with GVFS enabled
**Priority:** Must

---

### 4.3 Directory Listing

**ID:** FR-003
**Description:** List files and directories at a given path on an MTP device, formatted for Dired.
**Trigger:** Opening a `/mtp:` directory in Dired, or calling `directory-files` / `directory-files-and-attributes` on a `/mtp:` path.
**Inputs:** Tramp file name vector (method, host/device, localname/path).
**Processing / Business Rules:**
- Resolve the path to MTP object IDs by querying the device via CLI tools.
- Call `mtp-files` to get file listing; parse output to extract file ID, filename, size, parent ID, storage ID, and type.
- Filter to files/folders whose parent matches the target directory.
- Format output for Dired with synthetic Unix permissions (`-rw-r--r--` for files, `drwxr-xr-x` for directories), synthetic owner/group (`mtp`/`mtp`), real file size, and real modification date.
- Tramp's built-in file property cache (`tramp-set-file-property`) is used within the session. No custom caching layer.
**Outputs / Outcomes:** A directory listing that Dired can render, with file attributes.
**Acceptance Criteria:**
- [ ] `C-x C-f /mtp::/` opens a Dired buffer showing top-level folders
- [ ] Subdirectory navigation works (entering a folder shows its contents)
- [ ] File sizes display correctly
- [ ] Modification dates display correctly
- [ ] Empty directories display correctly
- [ ] Reverting the Dired buffer (`g`) re-queries the device
**Priority:** Must
**Notes:** `mtp-files` dumps ALL files on the device. Path-to-ID resolution must walk the object tree. Future optimization: the C bridge backend can list single directories via `LIBMTP_Get_Files_And_Folders`. Note for future: a proper caching layer would reduce redundant device queries and improve performance significantly.

---

### 4.4 File Download (Copy from Device)

**ID:** FR-004
**Description:** Download a file from an MTP device to the local filesystem.
**Trigger:** `copy-file` from device to local, `file-local-copy`, or opening a device file in a buffer.
**Inputs:** Source path on device (Tramp filename), destination local path.
**Processing / Business Rules:**
- Resolve source path to object ID.
- Call `mtp-getfile <object_id> <local_path>` to download.
- Report progress via `tramp-with-progress-reporter` (synchronous, blocks Emacs).
- On success, return the local path.
- On failure, signal `file-error` with the backend error message.
**Outputs / Outcomes:** File copied to local filesystem.
**Acceptance Criteria:**
- [ ] Copying a PDF from device to local directory works
- [ ] Opening a device file in Emacs (read into buffer) works
- [ ] Progress is shown in the minibuffer for files > 1 MB
- [ ] Copying a 0-byte file works
- [ ] Error is reported if the source file doesn't exist
**Priority:** Must

---

### 4.5 File Upload (Copy to Device)

**ID:** FR-005
**Description:** Upload a file from the local filesystem to an MTP device.
**Trigger:** `copy-file` from local to device, `write-region` to a device path, or Dired copy (`C`).
**Inputs:** Source local path, destination path on device (Tramp filename).
**Processing / Business Rules:**
- Resolve destination parent directory to object ID and storage ID.
- Call `mtp-sendfile <local_path> <parent_id> <storage_id>` to upload.
- Report progress synchronously.
- After upload, flush Tramp file properties for the parent directory so the next listing reflects the new file.
- On failure, signal `file-error`.
**Outputs / Outcomes:** File created on device.
**Acceptance Criteria:**
- [ ] Copying a local PDF to `/mtp::/Document/` works
- [ ] `write-region` to a device path works (save buffer to device)
- [ ] Dired copy (`C`) from local to device works
- [ ] Uploading to a nested subdirectory works
- [ ] Error is reported if device storage is full
- [ ] Error is reported if parent directory doesn't exist
**Priority:** Must

---

### 4.6 File Deletion

**ID:** FR-006
**Description:** Delete a file or empty directory from an MTP device.
**Trigger:** `delete-file` or `delete-directory` on a device path, or Dired delete (`D`).
**Inputs:** Path on device (Tramp filename).
**Processing / Business Rules:**
- Resolve path to object ID.
- Call `mtp-delfile <object_id>`.
- For `delete-directory` with RECURSIVE flag: recursively delete contents first (depth-first), then delete the directory.
- Flush Tramp file properties for the parent directory.
- On failure, signal `file-error`.
**Outputs / Outcomes:** Object removed from device.
**Acceptance Criteria:**
- [ ] Deleting a file from Dired works
- [ ] Deleting an empty directory works
- [ ] Recursive directory deletion works
- [ ] Error is reported if the object doesn't exist
- [ ] Parent directory listing updates after deletion
**Priority:** Must

---

### 4.7 Directory Creation

**ID:** FR-007
**Description:** Create a new directory on an MTP device.
**Trigger:** `make-directory` on a device path, or Dired mkdir (`+`).
**Inputs:** New directory path on device.
**Processing / Business Rules:**
- Resolve parent directory to object ID and storage ID.
- Call `mtp-newfolder <name> <parent_id> <storage_id>`.
- Flush Tramp file properties for the parent directory.
- For `make-directory` with PARENTS flag: create intermediate directories as needed.
**Outputs / Outcomes:** Directory created on device.
**Acceptance Criteria:**
- [ ] Creating a directory from Dired (`+`) works
- [ ] Creating nested directories with PARENTS flag works
- [ ] Error is reported if the parent doesn't exist (without PARENTS)
- [ ] Error is reported if the directory name already exists
**Priority:** Must

---

### 4.8 File Rename / Move

**ID:** FR-008
**Description:** Rename or move a file/directory on an MTP device.
**Trigger:** `rename-file` on device paths, or Dired rename (`R`).
**Inputs:** Source and destination paths on device.
**Processing / Business Rules:**
- Three-tier fallback strategy:
  1. **MoveObject**: Attempt `LIBMTP_Move_Object` (via CLI or bridge) for cross-directory moves. If the device supports it, this is a single fast operation.
  2. **Same-directory rename**: If source and destination are in the same directory, use `SetObjectPropValue` to change the filename in place.
  3. **Copy + delete**: Download file to temp, upload to new location with new name, delete original. Last resort.
- Flush Tramp file properties for both source and destination directories.
**Outputs / Outcomes:** File renamed or moved on device.
**Acceptance Criteria:**
- [ ] Renaming a file in Dired (`R`) within the same directory works
- [ ] Moving a file to a different directory works
- [ ] Renaming a directory works
- [ ] Fallback to copy+delete works when MoveObject is unsupported
**Priority:** Must
**Notes:** `mtp-tools` CLI doesn't expose MoveObject directly. The MVP may implement only same-dir rename + copy+delete fallback via CLI tools, with MoveObject deferred to the bridge backend. The CLI tool `mtp-connect` does not expose move either. The three-tier strategy is the target; MVP implementation may start with tiers 2 and 3 only.

---

### 4.9 Tab Completion

**ID:** FR-009
**Description:** Provide tab completion for device names and file paths in the minibuffer.
**Trigger:** User types `/mtp:` and presses TAB, or types `/mtp:DEVICE:/path` and presses TAB.
**Inputs:** Partial Tramp filename.
**Processing / Business Rules:**
- Device name completion: query connected devices via `mtp-detect`, return list of device identifiers.
- Path completion: query directory listing for the current path prefix, return matching filenames.
- Use `tramp-set-completion-function` and `file-name-all-completions` handler.
**Outputs / Outcomes:** Minibuffer completion candidates for devices and paths.
**Acceptance Criteria:**
- [ ] TAB after `/mtp:` lists connected device names
- [ ] TAB after `/mtp:DEVICE:/` lists root directory contents
- [ ] TAB after `/mtp:DEVICE:/Document/` lists subdirectory contents
- [ ] Completion works with empty host (auto-detect single device)
**Priority:** Must

---

### 4.10 Multi-Device Support

**ID:** FR-010
**Description:** Support multiple simultaneously connected MTP devices, each accessible via a distinct Tramp path.
**Trigger:** User connects multiple MTP devices.
**Inputs:** Device identifier in the Tramp host slot.
**Processing / Business Rules:**
- Each device is identified by its model name (spaces replaced with underscores), serial number, or USB bus location.
- `/mtp::/` with empty host: if exactly one device is connected, use it. If multiple are connected, signal an error asking the user to specify a device.
- `/mtp:Supernote_A5X:/` and `/mtp:Pixel_7:/` can be open simultaneously in separate Dired buffers.
- Each device maintains independent Tramp connection state.
**Outputs / Outcomes:** Multiple devices accessible simultaneously.
**Acceptance Criteria:**
- [ ] Two devices connected: each accessible via its own Tramp path
- [ ] Empty host with multiple devices signals a clear error listing available devices
- [ ] Disconnecting one device doesn't affect the other's connection state
- [ ] Device name, serial number, and bus location all work as identifiers
**Priority:** Must

---

### 4.11 Interactive Command: `mtp-browse`

**ID:** FR-011
**Description:** Open a Dired buffer for an MTP device, optionally prompting for device selection.
**Trigger:** `M-x mtp-browse`.
**Inputs:** Optional DEVICE and PATH arguments.
**Processing / Business Rules:**
- If no device specified and one device connected: open root of that device.
- If no device specified and multiple devices connected: prompt with `completing-read`.
- With prefix argument (`C-u`): always prompt for device even if only one is connected.
- PATH defaults to root (`/`).
- Opens Dired on `/mtp:DEVICE:/PATH`.
**Outputs / Outcomes:** Dired buffer showing device contents.
**Acceptance Criteria:**
- [ ] `M-x mtp-browse` opens Dired for a single connected device
- [ ] Prompts for device when multiple are connected
- [ ] `C-u M-x mtp-browse` always prompts
- [ ] Works with no devices connected (clear error message)
**Priority:** Must

---

### 4.12 Interactive Command: `mtp-list-devices`

**ID:** FR-012
**Description:** Display connected MTP devices in a dedicated buffer.
**Trigger:** `M-x mtp-list-devices`.
**Inputs:** None.
**Processing / Business Rules:**
- Detect all connected devices.
- Display in a dedicated `*MTP Devices*` buffer showing: model, manufacturer, serial number, storage capacity/free space, bus location.
- Each device entry is a button that opens `mtp-browse` for that device.
**Outputs / Outcomes:** Buffer listing connected devices.
**Acceptance Criteria:**
- [ ] Shows all connected MTP devices with their metadata
- [ ] Clicking a device entry opens Dired for that device
- [ ] Shows informative message when no devices are connected
- [ ] Storage capacity and free space are human-readable (e.g., "5.2 GB / 32.0 GB")
**Priority:** Must

---

### 4.13 Interactive Command: `mtp-jump`

**ID:** FR-013
**Description:** Jump to a bookmarked path on an MTP device using `completing-read`.
**Trigger:** `M-x mtp-jump`.
**Inputs:** Selection from `mtp-bookmarks` alist.
**Processing / Business Rules:**
- Present bookmark names via `completing-read`.
- Resolve selected bookmark to a device path.
- If device not specified, follow same logic as `mtp-browse` (auto-detect or prompt).
- Open Dired at the selected path.
**Outputs / Outcomes:** Dired buffer at the bookmarked path.
**Acceptance Criteria:**
- [ ] `M-x mtp-jump` shows bookmark names in completing-read
- [ ] Selecting a bookmark opens Dired at the corresponding device path
- [ ] Works with custom user-defined bookmarks
**Priority:** Must

---

### 4.14 Interactive Command: `mtp-disconnect`

**ID:** FR-014
**Description:** Disconnect from a device, cleaning up Tramp state.
**Trigger:** `M-x mtp-disconnect`.
**Inputs:** Optional DEVICE argument.
**Processing / Business Rules:**
- Flush all Tramp connection and file properties for the device.
- Kill the dummy Tramp connection process.
- If DEVICE not specified and multiple devices connected, prompt.
**Outputs / Outcomes:** Tramp state for the device is cleaned up. Subsequent access re-queries the device.
**Acceptance Criteria:**
- [ ] Disconnecting flushes cached state
- [ ] Accessing the device after disconnect re-establishes connection
- [ ] Disconnecting a device that's already disconnected is a no-op (no error)
**Priority:** Must

---

### 4.15 Error Handling: Device Disconnection

**ID:** FR-015
**Description:** Handle unexpected device disconnection gracefully.
**Trigger:** USB cable removed or device powered off during an operation.
**Inputs:** N/A (hardware event).
**Processing / Business Rules:**
- CLI process exits with non-zero status.
- Tramp handler catches the error and signals `file-error`.
- Connection properties are flushed.
- User-visible message: "MTP device disconnected: <device name>".
- Subsequent operations on the same path attempt reconnection.
**Outputs / Outcomes:** Clean error, no Emacs hang, reconnection works.
**Acceptance Criteria:**
- [ ] Unplugging during a file copy reports a clear error (no hang)
- [ ] Unplugging during Dired browsing reports a clear error
- [ ] Reconnecting the device and retrying works without restarting Emacs
**Priority:** Must

---

### 4.16 Error Handling: Missing Dependencies

**ID:** FR-016
**Description:** Fail fast with actionable instructions when libmtp CLI tools are not installed.
**Trigger:** Package load (`require 'mtp`).
**Inputs:** System PATH.
**Processing / Business Rules:**
- At load time, check that `mtp-detect` (or the configured program name) is available via `executable-find`.
- If not found, signal an error: `"mtp.el: required program 'mtp-detect' not found. Install with: brew install libmtp"`.
- The package does not load successfully — `(require 'mtp)` fails.
**Outputs / Outcomes:** Clear error with installation instructions.
**Acceptance Criteria:**
- [ ] `(require 'mtp)` signals error when `mtp-detect` is not installed
- [ ] Error message includes installation command (`brew install libmtp`)
- [ ] Package loads successfully when `mtp-detect` is available
**Priority:** Must

---

### 4.17 File System Info

**ID:** FR-017
**Description:** Report storage capacity and free space for a device.
**Trigger:** `file-system-info` on a device path (used by Dired to show free space).
**Inputs:** Tramp file name vector.
**Processing / Business Rules:**
- Return storage total, free, and available bytes from cached device metadata.
- Populated during device detection / connection setup.
**Outputs / Outcomes:** `(TOTAL FREE AVAIL)` list for Dired footer display.
**Acceptance Criteria:**
- [ ] Dired shows free space in the mode line or header for MTP directories
- [ ] Values match what `mtp-detect` reports
**Priority:** Should

---

## 5. Data Requirements

### 5.1 Key Data Entities

| Entity | Description | Source | Sensitivity |
|---|---|---|---|
| MTP Device | Connected device metadata (model, serial, bus location, storage info) | `mtp-detect` output | Low |
| MTP Object | File or directory on device (object ID, name, size, type, parent ID, modification date) | `mtp-files` output | Low |
| Bookmark | User-defined name → device path mapping | `mtp-bookmarks` defcustom | None |

### 5.2 Data Rules & Validation

- Object IDs are 32-bit unsigned integers, valid only within a session.
- Storage IDs are 32-bit unsigned integers, prefixed with `0x` in CLI output.
- File paths on devices use `/` as separator. Leading `/` represents the storage root.
- Device identifiers: model names have spaces replaced with underscores for Tramp host compatibility.

### 5.3 Data Retention & Lifecycle

- Tramp file properties persist for the Emacs session only (in-memory).
- No persistent on-disk cache.
- All cached data is invalidated on `mtp-disconnect` or Emacs restart.

---

## 6. Integration Requirements

| ID | External System | Direction | Method / Protocol | Frequency | Owner | Notes |
|---|---|---|---|---|---|---|
| INT-001 | `mtp-detect` | Inbound | CLI subprocess (`call-process`) | On device discovery | libmtp | Parse human-readable output |
| INT-002 | `mtp-files` | Inbound | CLI subprocess | On directory listing | libmtp | Returns ALL files; must filter by parent |
| INT-003 | `mtp-getfile` | Inbound | CLI subprocess | On file download | libmtp | `mtp-getfile <object_id> <local_path>` |
| INT-004 | `mtp-sendfile` | Outbound | CLI subprocess | On file upload | libmtp | `mtp-sendfile <local_path> <parent_id> <storage_id>` |
| INT-005 | `mtp-delfile` | Outbound | CLI subprocess | On file deletion | libmtp | `mtp-delfile <object_id>` |
| INT-006 | `mtp-newfolder` | Outbound | CLI subprocess | On directory creation | libmtp | `mtp-newfolder <name> <parent_id> <storage_id>` |
| INT-007 | Tramp | Bidirectional | Elisp API | Every file operation | Emacs built-in | Handler alist, connection/file property cache |

---

## 7. Non-Functional Requirements

| ID | Category | Requirement | Target / Metric |
|---|---|---|---|
| NFR-001 | Compatibility | Minimum Emacs version | 28.1 |
| NFR-002 | Compatibility | macOS support (MVP) | macOS 13+ (Apple Silicon and Intel) |
| NFR-003 | Compatibility | System dependency | `libmtp` via Homebrew (`brew install libmtp`) |
| NFR-004 | Performance | Directory listing latency | Acceptable for interactive use (< 5 seconds for typical device with < 2000 files) |
| NFR-005 | Performance | File transfer | Synchronous; progress reported for files > 1 MB |
| NFR-006 | Reliability | Device disconnection | No Emacs hang; clean error; reconnection without restart |
| NFR-007 | Reliability | Single-device MTP lock | Clear error message when another application holds the MTP session |
| NFR-008 | Usability | Error messages | All errors include actionable information (what failed, why, what to do) |
| NFR-009 | Testability | Unit tests | Mock-based tests for CLI output parsing and Tramp integration |
| NFR-010 | Testability | Integration tests | Manual testing with real devices (Supernote + Android) |
| NFR-011 | Code quality | Elisp conventions | No comments in code; `mtp-` prefix for all defcustom; package header `(emacs "28.1")` |
| NFR-012 | Distribution | Package archives | Codeberg (primary repo) + MELPA |
| NFR-013 | Licensing | License | GPL-compatible (GPL-3.0-or-later recommended) |

---

## 8. Constraints

| Type | Constraint | Impact |
|---|---|---|
| Protocol | MTP allows only one session per device at a time | User must close OpenMTP/Android File Transfer before using mtp.el |
| Protocol | MTP uses object handles, not file paths | Backend must resolve paths to 32-bit handles by walking the object tree |
| Protocol | Object handles are ephemeral (session-scoped) | Cannot persist handle mappings across sessions |
| Protocol | File size must be declared before upload | No streaming writes; file must exist locally before upload |
| Protocol | MoveObject is unsupported on many devices | Rename must implement fallback strategy (FR-008) |
| CLI | `mtp-files` dumps ALL files (no per-directory listing) | Full file list must be parsed and filtered; performance concern for devices with many files |
| CLI | Each CLI command opens/closes the USB device | Higher latency per operation compared to persistent connection |
| CLI | CLI output is human-readable, not structured | Output parsing via regex is fragile; must handle format variations across libmtp versions |
| Platform | macOS only for MVP | Linux support deferred to Phase 2 |
| Emacs | Minimum Emacs 28.1 | Required for built-in `transient` (Phase 2) and modern Tramp features |
| Code style | No comments in source code | Per project conventions |

---

## 9. Assumptions

| ID | Assumption | Risk if Wrong | Owner to Validate |
|---|---|---|---|
| A-001 | `libmtp` CLI output format is stable across versions | Parsing breaks on upgrade; need version-specific handling | Maintainer |
| A-002 | Supernote uses standard MTP without vendor extensions | Device-specific workarounds may be needed | Maintainer (test with device) |
| A-003 | `mtp-files` output is sufficient to reconstruct the directory tree | May need `mtp-folders` as well for parent-child resolution | Maintainer |
| A-004 | Tramp's built-in file property cache provides adequate session-level caching | Performance may require a custom caching layer (flagged for future) | Maintainer |
| A-005 | `brew install libmtp` is the only system dependency needed on macOS | libusb or other transitive deps may require separate installation | Maintainer |
| A-006 | Emacs 28.1 provides all needed Tramp APIs (`tramp-skeleton-*`, `tramp--with-startup`, etc.) | Some APIs may be 29+ only; may need compat shims | Maintainer |

---

## 10. Dependencies & Risks

| ID | Type | Description | Likelihood | Impact | Mitigation |
|---|---|---|---|---|---|
| R-001 | Dependency | `libmtp` CLI tools must be installed | Low (Homebrew available) | High (package non-functional without them) | Fail fast on load with install instructions (FR-016) |
| R-002 | Risk | CLI output format changes between libmtp versions | Low | Medium | Pin to known output patterns; add version detection |
| R-003 | Risk | `mtp-files` is too slow on devices with thousands of files | Medium | High | Future: C bridge backend with per-directory listing; caching layer |
| R-004 | Risk | MTP session conflicts with other applications | Medium | Medium | Detect and report clearly; document in README |
| R-005 | Risk | `tramp-gvfs.el` method name conflict on edge-case Linux setups | Low | Medium | Conditional registration based on `tramp-gvfs-enabled` (FR-002) |
| R-006 | Risk | Device-specific MTP quirks (non-standard behavior) | Medium | Medium | Test with multiple device types; handle errors gracefully |
| R-007 | Dependency | Tramp internal APIs may change between Emacs versions | Medium | High | Test against Emacs 28.1, 29.x, and 30.x; use documented APIs where possible |

---

## 11. Scope & Phasing

### 11.1 In Scope (Phase 1 / MVP)

| ID | Description |
|---|---|
| FR-001 | Device detection |
| FR-002 | Tramp method registration (conditional) |
| FR-003 | Directory listing (Dired) |
| FR-004 | File download (copy from device) |
| FR-005 | File upload (copy to device) |
| FR-006 | File deletion |
| FR-007 | Directory creation |
| FR-008 | File rename/move (tiers 2 and 3; tier 1 if CLI supports it) |
| FR-009 | Tab completion |
| FR-010 | Multi-device support |
| FR-011 | `mtp-browse` command |
| FR-012 | `mtp-list-devices` command |
| FR-013 | `mtp-jump` command |
| FR-014 | `mtp-disconnect` command |
| FR-015 | Disconnection error handling |
| FR-016 | Missing dependency error handling |
| FR-017 | File system info |
| — | Package structure: `mtp.el`, `mtp-tramp.el`, `mtp-backend.el` |
| — | Mock-based unit tests |
| — | macOS platform support |

### 11.2 Phase 2

| Priority | Feature | Notes |
|---|---|---|
| 1 | Async file transfers | Non-blocking transfers using `make-process`; Emacs stays responsive |
| 2 | Transient menu (`mtp-menu`) | Full transient-based command palette |
| 3 | C bridge backend (`mtp-bridge`) | Persistent connection, JSON protocol, per-directory listing |
| 4 | Linux support | Testing and fixes for Linux without GVFS |

### 11.3 Phase 3+ / Future

| Feature | Notes |
|---|---|
| `mtp-supernote.el` | Supernote-specific commands: browse exports, browse documents, sync folder, auto-sync, note conversion via `supernote-tool`, template management |
| FUSE backend | `simple-mtpfs` / `go-mtpfs` integration via `tramp-fuse.el` helpers |
| USB hotplug detection | Auto-detect device connection/disconnection |
| Batch operations | Transfer queue with retry logic |
| Device profiles | Per-device bookmark sets and sync rules |
| Storage visualization | Show storage usage breakdown by folder |
| Caching layer | Custom directory listing cache with TTL or write-invalidation for improved performance |
| MoveObject (tier 1 rename) | Full MoveObject support via bridge backend |

### 11.4 Parking Lot

- Wi-Fi HTTP transfer mode as alternative to USB/MTP (Supernote supports this)
- `.note` file preview/conversion on-the-fly when opening in Emacs
- Drag-and-drop integration (if Emacs supports it on the platform)

---

## 12. Open Questions

| ID | Question | Raised By | Assigned To | Due Date | Status |
|---|---|---|---|---|---|
| OQ-001 | Is `mtp-files` output alone sufficient to reconstruct the full directory tree, or is `mtp-folders` also needed? | Analyst | Maintainer | Before implementation | Open |
| OQ-002 | Does `mtp-sendfile` accept a destination filename or only parent ID + storage ID? (determines how file naming works on upload) | Analyst | Maintainer | Before FR-005 implementation | Open |
| OQ-003 | Which Tramp `tramp-skeleton-*` macros are available in Emacs 28.1 vs 29+ vs 30+? | Analyst | Maintainer | Before implementation | Open |
| OQ-004 | Can `mtp-connect` interactive mode be used as a persistent subprocess (send commands via stdin) to avoid per-command USB open/close? | Analyst | Maintainer | Phase 1 (potential optimization) | Open |
| OQ-005 | What is the maximum file count observed on a typical Supernote device? (impacts `mtp-files` parsing performance) | Analyst | Maintainer | Before FR-003 optimization | Open |
| OQ-006 | Does `mtp-delfile` support deleting non-empty directories, or must contents be deleted first? | Analyst | Maintainer | Before FR-006 implementation | Open |

---

## 13. Glossary

| Term | Definition |
|---|---|
| MTP | Media Transfer Protocol. USB protocol for transferring files between host and device. |
| libmtp | Open-source C library implementing the MTP initiator side. Provides CLI tools. |
| Tramp | Transparent Remote Access, Multiple Protocols. Emacs framework for remote file access. |
| GVFS | GNOME Virtual File System. Linux-only filesystem abstraction layer using D-Bus. |
| Object handle | 32-bit numeric identifier for a file or folder on an MTP device, valid only within a session. |
| Storage ID | 32-bit numeric identifier for a storage area on an MTP device (e.g., internal storage, SD card). |
| Dired | Emacs directory editor. Displays file listings and supports file management operations. |
| FUSE | Filesystem in Userspace. Framework for mounting custom filesystems without kernel modules (requires macFUSE on macOS). |
| transient | Emacs library for creating temporary command menus (built-in since Emacs 28.1). |
| Supernote | Brand of e-ink tablets by Ratta. Connects via standard MTP over USB. |

---

## 14. Appendices

### 14.1 Referenced Documents

- `docs/research/mtp-protocol-research.md` — MTP protocol, libmtp API, CLI tools, interfacing approaches
- `docs/research/tramp-integration-research.md` — Tramp internals, tramp-adb.el analysis, handler alist patterns
- `docs/research/package-design.md` — Full API design, user stories, configuration, transient menu layout
- `tramp-adb.el` — Reference implementation at `/opt/homebrew/Cellar/emacs-plus@30/30.2/share/emacs/30.2/lisp/net/tramp-adb.el`

### 14.2 Package File Structure

```
mtp.el/
├── mtp.el              Public API: interactive commands, customization, device discovery
├── mtp-tramp.el        Tramp method registration, handler alist, file operation handlers
├── mtp-backend.el      Backend abstraction over libmtp CLI tools
├── mtp-supernote.el    (Phase 3) Supernote-specific commands and defaults
└── docs/
    ├── REQUIREMENTS.md  This document
    └── research/
        ├── mtp-protocol-research.md
        ├── tramp-integration-research.md
        └── package-design.md
```

---

## Document History

| Version | Date | Author | Changes |
|---|---|---|---|
| 1.0 | 2025-07-15 | Requirements Analyst (AI-Assisted) | Initial draft |
