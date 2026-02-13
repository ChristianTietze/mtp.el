# mtp.el — Package Design

## Overview

mtp.el provides transparent access to MTP (Media Transfer Protocol) devices from Emacs. It integrates with Tramp to let you open, browse, edit, and manage files on MTP devices — such as a Supernote tablet — using standard Emacs workflows: Dired, `find-file`, `copy-file`, and friends.

The existing MTP support in Tramp (`tramp-gvfs.el`) requires GVFS and D-Bus, which are unavailable on macOS. mtp.el fills this gap by using `libmtp` CLI tools directly, with an optional FUSE backend for environments where macFUSE is available.

## User Stories

**Browsing device files:**
I plug in my Supernote via USB-C. I type `M-x mtp-browse` and see a Dired buffer of the device root. I navigate into `/Document/` and open a PDF. I can also type `C-x C-f /mtp::/Document/` and tab-complete my way through.

**Copying files to device:**
I have a PDF on my laptop I want to read on the Supernote. I open Dired on the local directory, mark the file, and `C` (copy) to `/mtp::/Document/`. The file transfers with progress reporting.

**Exporting notes from Supernote:**
After writing handwritten notes, I want the exported PDFs on my computer. I `M-x mtp-browse`, navigate to `/EXPORT/`, mark the PDFs, and copy them to a local folder.

**Quick access to common paths:**
I run `M-x mtp-jump` and get a completing-read of bookmarked device paths like "Documents", "Exports", "Screenshots". Selecting one opens Dired at that location.

**Multiple devices:**
I have a phone and a Supernote connected. `M-x mtp-list-devices` shows both. I select the Supernote and browse it. The device name appears in the Tramp path: `/mtp:Supernote_A5X:/Document/`.

**Disconnection handling:**
Mid-transfer, I accidentally unplug the USB cable. Emacs reports "MTP device disconnected" and the operation fails cleanly. Reconnecting and retrying works without restarting Emacs.

## File Name Syntax

```
/mtp:DEVICE:/path/on/device
```

DEVICE identification, in order of preference:
1. **Empty** (auto-detect single device): `/mtp::/Document/`
2. **Friendly name** (model or user-assigned): `/mtp:Supernote_A5X:/Document/`
3. **Serial number**: `/mtp:SN123456:/Document/`
4. **Bus location**: `/mtp:usb-001-002:/Document/`

When DEVICE is empty and exactly one MTP device is connected, it is used automatically (matching tramp-adb.el behavior). When multiple devices are connected, an error prompts the user to specify which one.

### Method Name

The method name is `"mtp"`. Since `tramp-gvfs.el` also registers `"mtp"` (but only when GVFS/D-Bus is available), mtp.el checks `tramp-gvfs-enabled` at load time:
- If GVFS is not available (macOS, or Linux without GNOME): register as `"mtp"`
- If GVFS is available: register as `"mtpfs"` and warn

## Package Structure

```
mtp.el/
├── mtp.el              Main entry point, autoloads, customization, device management
├── mtp-tramp.el        Tramp method registration and file operation handlers
├── mtp-backend.el      Backend abstraction: libmtp CLI and FUSE backends
└── docs/
    └── package-design.md
```

### mtp.el

Public API, interactive commands, customization group, device discovery, transient menu. Requires `mtp-tramp` and `mtp-backend`.

### mtp-tramp.el

Tramp integration: method registration, handler alist, file operation implementations. Follows the `tramp-adb.el` pattern. Requires `tramp`.

### mtp-backend.el

Backend abstraction layer. Defines a generic interface for MTP operations (list files, get file, put file, delete file, make directory) and provides two implementations:
- **libmtp backend** (default): uses `mtp-detect`, `mtp-files`, `mtp-getfile`, `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`
- **FUSE backend** (optional): uses `simple-mtpfs` (preferred on macOS, available via Homebrew) or `go-mtpfs`/`jmtpfs` to mount the device, then delegates to local filesystem operations

## Public API

### Interactive Commands

#### `mtp-list-devices`

Display connected MTP devices in a dedicated buffer.

```elisp
(defun mtp-list-devices ()
  "Display a list of connected MTP devices.")
```

Shows device model, serial number, storage capacity, and connection status. Each entry is a button that opens `mtp-browse` for that device.

#### `mtp-browse`

Browse an MTP device in Dired.

```elisp
(defun mtp-browse (&optional device path)
  "Open a Dired buffer for DEVICE at PATH.
When called interactively, prompt for device if multiple are
connected.  PATH defaults to root.")
```

With prefix argument, always prompt for device selection even if only one is connected.

#### `mtp-jump`

Jump to a bookmarked device path.

```elisp
(defun mtp-jump ()
  "Jump to a bookmarked path on an MTP device.
Prompts with `completing-read' from `mtp-bookmarks'.")
```

#### `mtp-disconnect`

Disconnect from a device, cleaning up Tramp state.

```elisp
(defun mtp-disconnect (&optional device)
  "Disconnect from DEVICE, cleaning up Tramp connections and caches.")
```

#### `mtp-menu`

Open transient menu for MTP operations.

```elisp
(defun mtp-menu ()
  "Open the MTP operations transient menu.")
```

### Non-Interactive Functions

#### `mtp-devices`

```elisp
(defun mtp-devices ()
  "Return a list of connected MTP devices.
Each element is a plist with keys :name :serial :bus-location
:manufacturer :model :storage-total :storage-free.")
```

#### `mtp-device-connected-p`

```elisp
(defun mtp-device-connected-p (&optional device)
  "Return non-nil if DEVICE is connected.
DEVICE is a name, serial, or bus location string.")
```

## Tramp Integration

### Method Registration

```elisp
(defconst mtp-tramp-method "mtp")

(tramp--with-startup
 (add-to-list 'tramp-methods `(,mtp-tramp-method))
 (add-to-list 'tramp-default-host-alist `(,mtp-tramp-method nil ""))
 (tramp-set-completion-function
  mtp-tramp-method '((mtp-tramp-parse-device-names ""))))
```

### Handler Alist

Following `tramp-adb.el`, the handler alist maps file operations to implementations. Operations fall into three categories:

**Custom MTP handlers** (operations requiring device-specific logic):
- `file-attributes` — from cached file listing
- `file-exists-p` — from cached file listing
- `file-local-copy` — `mtp-getfile` to temp file
- `file-writable-p` — MTP devices are generally writable
- `write-region` — write to temp, then `mtp-sendfile`
- `copy-file` — `mtp-getfile`/`mtp-sendfile`
- `rename-file` — copy + delete (MTP has no native rename)
- `delete-file` — `mtp-delfile`
- `delete-directory` — recursive delete via backend
- `make-directory` — `mtp-newfolder`
- `directory-files-and-attributes` — from cached file listing
- `file-name-all-completions` — from cached file listing
- `file-system-info` — device storage info

**Tramp default handlers** (work without customization):
- `access-file`, `add-name-to-file`, `copy-directory`
- `directory-file-name`, `directory-files`
- `expand-file-name`, `file-accessible-directory-p`
- `file-directory-p`, `file-equal-p`, `file-in-directory-p`
- `file-local-name`, `file-modes`, `file-name-as-directory`
- `file-name-directory`, `file-name-nondirectory`
- `file-newer-than-file-p`, `file-regular-p`, `file-remote-p`
- `file-symlink-p`, `file-truename`
- `insert-directory`, `insert-file-contents`
- `make-auto-save-file-name`, `make-nearby-temp-file`
- `set-visited-file-modtime`, `verify-visited-file-modtime`

**Ignored operations** (not applicable to MTP):
- `dired-compress-file`, `file-acl`, `set-file-acl`
- `file-ownership-preserved-p`, `file-selinux-context`, `set-file-selinux-context`
- `file-notify-add-watch`, `file-notify-rm-watch`, `file-notify-valid-p`
- `make-symbolic-link`, `vc-registered`
- `exec-path`, `process-file`, `make-process`, `start-file-process`, `shell-command`

### Connection Management

Unlike ADB, MTP has no persistent shell session. Connection management uses a cache-oriented approach:

1. On first access to a device path, `mtp-tramp-maybe-open-connection` runs:
   - Detect the target device via `mtp-detect`
   - Resolve DEVICE identifier to a bus/device number
   - Cache the full file listing (MTP devices are typically small)
   - Create a dummy process for the Tramp connection buffer
   - Store device metadata as connection properties

2. File operations check the cache first, falling back to fresh device queries.

3. Write operations (put, delete, mkdir, rename) invalidate affected cache entries.

4. `mtp-disconnect` flushes all connection and file properties.

### Caching Strategy

MTP devices (especially e-ink tablets) have relatively few files (hundreds to low thousands). The file listing is cached aggressively:

- Full directory listing cached per-directory via `tramp-set-file-property`
- File attributes cached per-file
- Cache invalidated on any write operation to the affected directory
- Manual cache flush via `mtp-disconnect` or Tramp's `C-u C-u` prefix on file operations

## Dired Integration

Dired works through Tramp automatically. Opening `/mtp::/Document/` in Dired shows the directory listing. Standard Dired operations work:

- `C` (copy) — copies files to/from device
- `R` (rename) — moves files (implemented as copy + delete)
- `D` (delete) — deletes files from device
- `+` (mkdir) — creates directories on device
- `g` (revert) — refreshes the listing from device

### Insert Directory

The `insert-directory` handler formats MTP file listings in a format Dired can parse. Since MTP provides limited metadata (no Unix permissions, owner, or group), the listing uses synthetic values:

```
  -rw-r--r-- 1 mtp mtp  12345 2024-01-15 10:30 document.pdf
  drwxr-xr-x 1 mtp mtp      0 2024-01-15 10:30 subfolder
```

## Configuration

```elisp
(defgroup mtp nil
  "Access MTP devices from Emacs."
  :group 'files
  :group 'tramp
  :prefix "mtp-")

(defcustom mtp-program "mtp-detect"
  "Program used to detect MTP devices."
  :type 'string)

(defcustom mtp-getfile-program "mtp-getfile"
  "Program used to download files from MTP devices."
  :type 'string)

(defcustom mtp-sendfile-program "mtp-sendfile"
  "Program used to upload files to MTP devices."
  :type 'string)

(defcustom mtp-files-program "mtp-files"
  "Program used to list files on MTP devices."
  :type 'string)

(defcustom mtp-delfile-program "mtp-delfile"
  "Program used to delete files from MTP devices."
  :type 'string)

(defcustom mtp-newfolder-program "mtp-newfolder"
  "Program used to create folders on MTP devices."
  :type 'string)

(defcustom mtp-backend 'auto
  "Backend to use for MTP operations.
`auto' detects available tools and picks the best option.
`libmtp' uses mtp-tools CLI directly.
`fuse' uses go-mtpfs or jmtpfs to mount the device."
  :type '(choice (const :tag "Auto-detect" auto)
                 (const :tag "libmtp CLI tools" libmtp)
                 (const :tag "FUSE mount" fuse)))

(defcustom mtp-fuse-program "simple-mtpfs"
  "FUSE mount program for MTP devices.
Used when `mtp-backend' is `fuse' or `auto' with macFUSE available.
`simple-mtpfs' is recommended on macOS (brew install simple-mtpfs)."
  :type 'string)

(defcustom mtp-bookmarks
  '(("Documents" . "/Document/")
    ("Notes" . "/Note/")
    ("Exports" . "/EXPORT/")
    ("Inbox" . "/INBOX/")
    ("Screenshots" . "/SCREENSHOT/")
    ("Templates" . "/MyStyle/")
    ("Root" . "/"))
  "Alist of bookmark names to device paths.
Used by `mtp-jump' for quick navigation."
  :type '(alist :key-type string :value-type string))

(defcustom mtp-default-device nil
  "Default device to use when multiple are connected.
A string matching a device name, serial number, or bus location.
When nil, prompt the user."
  :type '(choice (const :tag "Always prompt" nil)
                 string))

(defcustom mtp-auto-revert nil
  "When non-nil, auto-revert MTP Dired buffers periodically."
  :type 'boolean)
```

## Transient Menu

```
MTP Device Operations
──────────────────────

 Navigation
 b  Browse device files
 j  Jump to bookmark
 l  List connected devices

 File Operations
 c  Copy file to device
 f  Copy file from device

 Device
 d  Disconnect
 i  Device info
 r  Refresh file cache

 Supernote
 e  Browse exports
 n  Browse documents
 s  Sync folder
```

```elisp
(require 'transient)

(transient-define-prefix mtp-menu ()
  "MTP device operations."
  ["Navigation"
   ("b" "Browse device" mtp-browse)
   ("j" "Jump to bookmark" mtp-jump)
   ("l" "List devices" mtp-list-devices)]
  ["File Operations"
   ("c" "Copy to device" mtp-copy-to-device)
   ("f" "Copy from device" mtp-copy-from-device)]
  ["Device"
   ("d" "Disconnect" mtp-disconnect)
   ("i" "Device info" mtp-device-info)
   ("r" "Refresh cache" mtp-refresh-cache)]
  ["Supernote"
   ("e" "Browse exports" mtp-supernote-exports)
   ("n" "Browse documents" mtp-supernote-documents)
   ("s" "Sync folder" mtp-supernote-sync)])
```

## Error Handling

### Device Disconnection

When a device is disconnected mid-operation:
1. The underlying `mtp-*` process exits with a non-zero status
2. The Tramp handler catches this and signals a `file-error`
3. The connection properties are flushed
4. A user-visible message: "MTP device disconnected: <device name>"
5. Subsequent operations on the same device path attempt reconnection

### Permission Errors

MTP devices don't use Unix permissions. Write failures (e.g., read-only storage) are reported as `file-error` with the backend's error message.

### Progress Reporting

Large file transfers use `tramp-with-progress-reporter` (same as tramp-adb.el) to show progress in the minibuffer. The backend reports bytes transferred when available.

### Missing Dependencies

At load time, mtp.el checks for required programs:
- If no MTP tools are found, `mtp-backend` is set to `nil` and all commands signal a helpful error: "MTP tools not found. Install with: brew install libmtp"
- If only FUSE tools are available but macFUSE is missing, falls back to libmtp or reports the issue

## Sample Usage Session

```
;; Plug in Supernote via USB-C

M-x mtp-list-devices RET
;; Buffer shows:
;;   Supernote A5X (SN: ABC123)
;;     Storage: Internal Storage (5.2 GB / 32.0 GB)
;;     Bus: usb-001-003

M-x mtp-browse RET
;; Dired buffer opens at /mtp:Supernote_A5X:/
;;   drwxr-xr-x  1 mtp mtp     0 Jan 15 10:30 Document/
;;   drwxr-xr-x  1 mtp mtp     0 Jan 15 10:30 EXPORT/
;;   drwxr-xr-x  1 mtp mtp     0 Jan 15 10:30 INBOX/
;;   drwxr-xr-x  1 mtp mtp     0 Jan 15 10:30 MyStyle/
;;   drwxr-xr-x  1 mtp mtp     0 Jan 15 10:30 Note/
;;   drwxr-xr-x  1 mtp mtp     0 Jan 15 10:30 SCREENSHOT/

;; Navigate to EXPORT, mark PDFs, copy to local folder:
;; (standard Dired operations, just works)

;; Or use find-file directly:
C-x C-f /mtp::/Document/ TAB
;; Tab completes files on device
```

## Package Dependencies

| Package | Source | Required | Purpose |
|---------|--------|----------|---------|
| `tramp` | built-in | yes | File name handling, connection management |
| `transient` | built-in (28+) / MELPA | yes | Menu interface |
| `libmtp` | system (`brew install libmtp`) | yes* | MTP CLI tools |
| `simple-mtpfs` | system (`brew install simple-mtpfs`) | no | Optional FUSE backend (preferred on macOS) |
| `macFUSE` | system | no | Required only for FUSE backend |

*Required when using the libmtp backend (default).

### Emacs Version

Minimum Emacs 28.1 (for `transient` built-in and modern Tramp features).

### Package Header

```elisp
;; Package-Requires: ((emacs "28.1"))
```

## Supernote Device Details

Supernote tablets (A5X, A6X, A5X2 Manta, A6X2 Nomad) use Rockchip SoCs and identify via MTP as:

| Property | Value |
|----------|-------|
| USB Vendor ID | `0x2207` (Rockchip) |
| Manufacturer | `"Supernote"` |
| Model | e.g. `"Supernote A6 X2 Nomad"` |
| Storage | `"Internal shared storage"` (~26 GB usable of 32 GB) |
| MTP version | 1.00 |

### Folder Structure

| Folder | Purpose |
|--------|---------|
| `Document/` | PDFs, EPUBs, imported reading material |
| `Note/` | Handwritten notebooks (`.note` files) |
| `EXPORT/` | On-device exports (PDF, PNG, TXT, DOCX) |
| `INBOX/` | Files received via Partner app, Wi-Fi transfer, or Supernote Linking |
| `MyStyle/` | Custom templates (PNG, 1404x1872 px for A5X) and screensavers |
| `SCREENSHOT/` | Device screenshots |
| `fonts/` | Custom fonts (under Document/) |

### File Formats

- **`.note`** — Proprietary binary format for handwritten notebooks. Not yet open-sourced by Ratta. Community tools exist for conversion: `supernote-tool` (Python, `pip install supernotelib`) converts to PDF, PNG, SVG, TXT.
- **`.mark`** — Proprietary annotation overlay files stored alongside annotated PDFs.
- Export formats available on-device: PDF, PNG, TXT, DOCX.

### macOS Connection Notes

- macOS Finder does not support MTP natively
- `simple-mtpfs` is available via Homebrew (`brew install simple-mtpfs`) and is the most reliable FUSE option
- USB-A to USB-C adapters are sometimes more reliable than direct USB-C to USB-C cables
- Device screen must be unlocked for MTP access

## Stretch Goals

### Supernote-Specific Features

- **Auto-sync**: Watch a local folder and automatically push new files to the device when connected
- **Export collection**: One-command to pull all new exports since last sync, tracking what was already pulled
- **Note conversion**: Integrate `supernote-tool` (`pip install supernotelib`) to convert `.note` files to PDF/PNG/SVG on the fly when opening them in Emacs
- **Template management**: Push PNG templates to `/MyStyle/` with validation of dimensions (1404x1872 for A5X portrait)
- **Browse & Access**: Support the Wi-Fi HTTP transfer mode as an alternative to USB/MTP (no cable needed)

### General MTP Features

- **Async transfers**: Non-blocking file transfers using `async.el` or `make-process`
- **Batch operations**: Transfer queue with retry logic
- **Device profiles**: Per-device bookmark sets and sync rules
- **USB hotplug detection**: Auto-detect device connection/disconnection (via polling or system events)
- **Storage visualization**: Show storage usage breakdown by folder
