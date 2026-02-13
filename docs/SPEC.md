# Solution Specification: mtp.el

**Version:** 2.0
**Date:** 2026-02-13
**Author:** Solution Architect (AI-Assisted)
**Status:** Draft
**Source Requirements:** docs/REQUIREMENTS.md

---

## 1. Executive Summary

mtp.el is an Emacs Lisp package that provides transparent MTP (Media Transfer Protocol) device access from Emacs via Tramp integration. It targets macOS (and Linux without GVFS) where Tramp's built-in GVFS-based MTP support is unavailable. The package supports two backends: (1) libmtp CLI tools as subprocesses (`call-process`) with a full file listing cache, and (2) an optional Emacs dynamic module (`mtp-module`) linking directly against the libmtp C library for persistent connections, per-directory listing, and native rename/move. The module backend is used automatically when available; the CLI backend serves as a universal fallback. The package follows `tramp-adb.el` patterns closely and is designed for MELPA distribution.

---

## 2. Architecture Overview

### 2.1 Architecture Style

Four-layer library with clear dependency flow and a backend dispatch layer. Not a client-server system — a single Emacs Lisp package with internal module boundaries and an optional compiled C component.

**Justification**: The backend abstraction isolates CLI output parsing fragility (Constraint: "CLI output is human-readable, not structured") and the dynamic module's FFI surface behind a common dispatch interface. The Tramp handler layer operates identically regardless of which backend is active. The module is optional — the package is fully functional with CLI tools alone.

### 2.2 System Component Map

```text
┌──────────────────────────────────────────────────┐
│  mtp.el                                           │
│  Public API: commands, customization, device      │
│  registry, mtp-devices-mode, transient menu       │
└──────────────────────┬───────────────────────────┘
                       │ requires
┌──────────────────────▼───────────────────────────┐
│  mtp-tramp.el                                     │
│  Tramp method registration, handler alist,        │
│  file operation handlers, connection management   │
│  CLI path: object tree cache, path-to-ID          │
│  Module path: direct libmtp calls via dispatch    │
└──────────────────────┬───────────────────────────┘
                       │ requires
┌──────────────────────▼───────────────────────────┐
│  mtp-backend.el                                    │
│  Backend dispatch: module or CLI                   │
│  mtp-backend-type = 'module | 'cli                │
│  Diagnostic: mtp-backend-info                      │
│  tramp-message logging at dispatch boundary        │
└───────────┬──────────────────────┬───────────────┘
            │                      │
   ┌────────▼────────┐    ┌───────▼────────┐
   │  mtp-module.el   │    │  CLI functions  │
   │  (optional)      │    │  call-process   │
   │  Loads compiled  │    │  wrappers, rx   │
   │  mtp-module.dylib│    │  output parsing │
   └────────┬─────────┘    └───────┬────────┘
            │                      │
   ┌────────▼────────┐    ┌───────▼────────┐
   │  mtp-module.c    │    │  libmtp CLI    │
   │  Dynamic module  │    │  mtp-detect    │
   │  Links libmtp    │    │  mtp-files     │
   │  Persistent conn │    │  mtp-getfile   │
   │  user-ptr handles│    │  mtp-sendfile  │
   └────────┬─────────┘    │  mtp-delfile   │
            │              │  mtp-newfolder │
            │              └───────┬────────┘
            │                      │
            └──────────┬───────────┘
                       │ libusb
                ┌──────▼───────┐
                │ MTP Device   │
                │ (USB)        │
                └──────────────┘
```

### 2.3 Communication Patterns

**CLI backend**: Synchronous subprocess invocation via `call-process`. Each CLI invocation opens and closes the USB device. Full file listing cached on first access; all read operations served from cache. Write operations invalidate cache via full re-fetch.

**Module backend**: Direct C function calls via Emacs dynamic module interface. Persistent device connection held as `user-ptr` (one per device, multiple devices supported simultaneously). No caching in the backend — each operation queries the device directly through the persistent connection. Tramp's built-in file property cache provides session-level caching at the handler layer.

---

## 3. Technology Stack

| Layer | Technology | Version | Justification (Req IDs) |
|---|---|---|---|
| Language | Emacs Lisp | — | Only option for Emacs packages (NFR-011) |
| Module language | C11 | — | Required for Emacs dynamic modules; matches libmtp |
| Min Emacs | 28.1 | 28.1+ | NFR-001; modern Tramp APIs, built-in cl-lib |
| Tramp | built-in | — | FR-002, INT-007; file name handler framework |
| cl-lib | built-in | — | cl-letf (testing), cl-loop, cl-defstruct |
| seq | built-in | — | Sequence operations |
| rx | built-in | — | Structured regexps for CLI parsing (INT-001-006) |
| System dep | libmtp | 1.1.22+ | NFR-003; `brew install libmtp` |
| Module API | emacs-module.h | — | Built-in since Emacs 25; dynamic module FFI |
| Testing | ERT (built-in) | — | NFR-009; cl-letf for mocking |
| CI | Forgejo Actions | — | NFR-012; silex/emacs containers |
| Linting | package-lint + checkdoc | — | NFR-011; MELPA requirement |
| License | GPL-3.0-or-later | — | NFR-013 |
| Distribution | Codeberg + MELPA | — | NFR-012 |

No external Elisp dependencies. The dynamic module is optional — CLI fallback always available.

`tramp-skeleton-*` macros (Emacs 29+) are NOT used. All handlers implement boilerplate manually for Emacs 28.1 compatibility (DA-03).

---

## 4. Data Architecture

### 4.1 Data Entities

Three runtime entities. None persisted to disk (except `mtp-known-devices` via `customize-save-variable`).

**MTP Device** — connected device metadata:

```elisp
(:name "Supernote_A5_X"
 :model "Supernote A5 X"
 :manufacturer "Ratta"
 :serial "ABC123"
 :bus 1
 :devnum 3
 :storage-id #x00010001
 :storage-total 34359738368
 :storage-free 5590425600)
```

Source: `mtp-detect` CLI output or `mtp-module-detect` (INT-001). Stored as Tramp connection property `"mtp-device"`.

**MTP Object** — file or directory on device:

```elisp
(:id 1234
 :name "document.pdf"
 :size 5242880
 :type file
 :parent-id 567
 :storage-id #x00010001
 :mtime 1705312200)
```

Source: CLI backend (`mtp-files` output, INT-002) or module backend (`LIBMTP_Get_Files_And_Folders`). The plist schema is identical regardless of backend.

**Known Device** — user-facing device registry entry:

```elisp
;; Key: serial number (stable across reconnects)
;; Value: plist with user-customizable name and per-device bookmarks
("ABC123" . (:name "Supernote_A5_X" :bookmarks nil))
```

Source: Auto-populated on first connection, persisted via `customize-save-variable`. Users customize names and bookmarks via `M-x customize-variable mtp-known-devices`.

### 4.2 CLI Output Parsing

**`mtp-detect`** — device detection:

```text
Manufacturer: Ratta
Model: Supernote A5 X
Serial number: ABC123
  Storage ID: 0x00010001
  MaxCapacity: 25769803776
  FreeSpaceInBytes: 5590425600
```

Parse strategy: `rx`-based regexp extraction of `Manufacturer:`, `Model:`, `Serial number:`, `Storage ID:`, `MaxCapacity:`, `FreeSpaceInBytes:` lines. Multiple devices split on `Device N` markers.

**`mtp-files`** — flat file listing:

```text
File ID: 1234
   Filename: document.pdf
   File size 5242880 (5120 KB) bytes
   Parent ID: 567
   Storage ID: 0x00010001
   Filetype: unknown
```

Parse strategy: split on blank lines into blocks, extract fields via line-prefix matching within each block. `Filetype: FOLDER` indicates directory.

**`mtp-getfile`, `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`** — exit code 0 = success, stderr for error messages.

### 4.3 Caching Architecture

#### CLI Backend

```text
Tramp Connection Properties (per device)
├── "mtp-backend-type"  → 'cli
├── "mtp-device"        → device plist
├── "mtp-object-tree"   → hash-table: object-id → object plist
├── "mtp-path-index"    → hash-table: absolute-path → object-id
└── "mtp-root-objects"  → list of object-ids at storage root

Tramp File Properties (per path, per device)
├── "file-attributes"   → attributes list (standard Emacs format)
├── "file-exists-p"     → t/nil
└── "directory-files"   → list of filenames
```

**Cache lifecycle (CLI):**

1. **Populate**: On first access (`mtp-tramp-maybe-open-connection`), run `mtp-detect` then `mtp-files`. Parse all objects. Build `mtp-object-tree` (hash by ID) and `mtp-path-index` (hash by resolved path). O(n) where n = total files on device.

2. **Read**: All `file-attributes`, `directory-files`, `file-exists-p`, `file-name-all-completions` served from cache. Zero CLI calls for reads after initial load.

3. **Invalidate on write**: After `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`, or rename: flush Tramp file properties for affected directories, re-run `mtp-files`, rebuild object tree and path index.

4. **Manual flush**: `mtp-disconnect` flushes all connection and file properties. Dired `g` (revert) flushes file properties for that directory.

#### Module Backend

```text
Tramp Connection Properties (per device)
├── "mtp-backend-type"     → 'module
├── "mtp-device"           → device plist
├── "mtp-device-handle"    → user-ptr (LIBMTP_mtpdevice_t*)
└── "mtp-default-storage"  → integer storage-id
```

**No custom caching for the module backend.** Each Tramp handler operation queries the device directly through the persistent connection via `mtp-module-*` functions. Tramp's built-in file property cache (`tramp-set-file-property` / `tramp-get-file-property`) provides session-level caching at the handler layer — Dired `g` (revert) flushes it. The persistent connection eliminates USB open/close overhead, making uncached per-operation queries fast enough for interactive use.

### 4.4 Path Resolution

MTP uses object handles, not paths. The Tramp localname `/Document/subfolder/file.pdf` must resolve to an object ID.

**CLI backend:**

```text
resolve-path("/Document/subfolder/file.pdf"):
  1. Look up "/Document/subfolder/file.pdf" in mtp-path-index hash table
  2. Return object plist if found, nil if not
  → O(1) after initial tree build
```

The path index is built by walking all objects once, reconstructing paths by following parent-id chains from each object to the root.

**Module backend:**

```text
mtp-module-resolve-path(handle, storage-id, "/Document/subfolder/file.pdf"):
  1. Split path on "/"
  2. Start at root (parent_id = 0)
  3. For each component, call LIBMTP_Get_Files_And_Folders(dev, storage, parent)
  4. Scan results for matching name, get its object ID
  5. Return final object's plist, or nil if any component not found
  → O(d) where d = path depth, each step is a single libmtp call
```

Multiple storages: at root level (parent_id = 0), if storage-id is 0 the module searches all storages. This handles devices with SD cards transparently.

### 4.5 Sensitive Data

None. MTP object metadata (filenames, sizes, dates) is not sensitive per REQUIREMENTS.md Section 5.1 (Sensitivity: "Low" / "None").

---

## 5. API Specification

### 5.1 Customization Group

```elisp
(defgroup mtp nil
  "Access MTP devices from Emacs."
  :group 'files
  :group 'tramp
  :prefix "mtp-")
```

### 5.2 Customization Variables

| Variable | Type | Default | Req |
|---|---|---|---|
| `mtp-detect-program` | string | `"mtp-detect"` | INT-001 |
| `mtp-files-program` | string | `"mtp-files"` | INT-002 |
| `mtp-getfile-program` | string | `"mtp-getfile"` | INT-003 |
| `mtp-sendfile-program` | string | `"mtp-sendfile"` | INT-004 |
| `mtp-delfile-program` | string | `"mtp-delfile"` | INT-005 |
| `mtp-newfolder-program` | string | `"mtp-newfolder"` | INT-006 |
| `mtp-known-devices` | alist (serial -> plist) | `nil` | FR-010 |
| `mtp-default-bookmarks` | alist (name -> path) | Supernote defaults | FR-013 |
| `mtp-default-device` | string or nil | `nil` | FR-010 |

**`mtp-known-devices` structure:**

```elisp
(defcustom mtp-known-devices nil
  "Alist of known MTP devices.
Each entry is (SERIAL . PLIST) where PLIST contains:
  :name      User-facing name (appears in Tramp paths and prompts)
  :bookmarks Per-device bookmark alist, or nil to use defaults"
  :type '(alist
          :key-type (string :tag "Serial number")
          :value-type (plist :options
                       ((:name (string :tag "Display name"))
                        (:bookmarks
                         (choice (const :tag "Use defaults" nil)
                                 (alist :key-type string
                                        :value-type string)))))))
```

**`mtp-default-bookmarks` defaults:**

```elisp
(defcustom mtp-default-bookmarks
  '(("Documents"   . "/Document/")
    ("Notes"       . "/Note/")
    ("Exports"     . "/EXPORT/")
    ("Inbox"       . "/INBOX/")
    ("Templates"   . "/MyStyle/")
    ("Screenshots" . "/SCREENSHOT/"))
  "Default bookmarks used when a device has no per-device bookmarks."
  :type '(alist :key-type string :value-type string))
```

### 5.3 Interactive Commands

#### `mtp-browse` (FR-011)

```text
(mtp-browse &optional DEVICE PATH)

Opens Dired at /mtp:DEVICE:/PATH.
  - No DEVICE, one device connected -> use it
  - No DEVICE, multiple devices -> completing-read prompt
  - C-u prefix -> always prompt for device
  - PATH defaults to "/"
  - No devices -> user-error with message
```

#### `mtp-list-devices` (FR-012)

```text
(mtp-list-devices)

Displays *MTP Devices* buffer in mtp-devices-mode.
  - Each device: model, manufacturer, serial, storage (human-readable)
  - Each entry is a text button -> calls mtp-browse for that device
  - No devices -> informative message
```

#### `mtp-jump` (FR-013)

```text
(mtp-jump)

completing-read from per-device bookmarks (or mtp-default-bookmarks).
  - Resolves device (auto-detect or prompt)
  - Looks up serial in mtp-known-devices for per-device :bookmarks
  - Falls back to mtp-default-bookmarks if :bookmarks is nil
  - Opens Dired at selected path
```

#### `mtp-disconnect` (FR-014)

```text
(mtp-disconnect &optional DEVICE)

Flushes all Tramp connection/file properties for DEVICE.
  - Kills dummy connection process
  - Module backend: closes device handle via mtp-module-close
  - Multiple devices, no DEVICE arg -> prompt
  - Already disconnected -> no-op (no error)
```

### 5.4 Non-Interactive Public Functions

```text
(mtp-devices) -> list of device plists
  Calls mtp-backend-detect, returns structured data.
  Reqs: FR-001

(mtp-device-connected-p &optional DEVICE) -> boolean
  Checks if DEVICE (name/serial/bus string) is connected.

(mtp-backend-info) -> plist
  Returns diagnostic information about the active backend.
  Module: (:type module :libmtp-version "1.1.22" :module-api-version 1)
  CLI:    (:type cli :programs (:detect "/opt/homebrew/bin/mtp-detect" ...))
```

### 5.5 MTP Devices Mode

```elisp
(define-derived-mode mtp-devices-mode special-mode "MTP Devices"
  "Major mode for the *MTP Devices* buffer.")
```

| Key | Binding | Action |
|---|---|---|
| `RET` | `mtp-devices-browse` | Open Dired for device at point |
| `g` | `mtp-devices-refresh` | Re-detect devices, refresh buffer |
| `d` | `mtp-devices-disconnect` | Disconnect device at point |

### 5.6 Known Devices Auto-Registration

```text
Device connects (serial "ABC123", model "Supernote A5 X"):
  1. Look up "ABC123" in mtp-known-devices
  2. Found -> use stored :name
  3. Not found -> auto-register:
     a. Generate name: "Supernote_A5_X" (spaces -> underscores)
     b. Check uniqueness against existing :name values
     c. Conflict -> append "_2", "_3", etc.
     d. Add ("ABC123" . (:name "Supernote_A5_X" :bookmarks nil))
     e. Persist via customize-save-variable
```

### 5.7 Tramp File Name Syntax

```text
/mtp:DEVICE:/path/on/device
```

DEVICE resolution order:
1. Match against `:name` in `mtp-known-devices` -> get serial -> match connected
2. Match against raw device model/serial/bus (unregistered devices)
3. Empty DEVICE: auto-detect single device; error if multiple

### 5.8 Tramp Method Registration

```text
Check (bound-and-true-p tramp-gvfs-enabled):
  - nil  -> register as "mtp"
  - non-nil -> register as "mtpfs", emit warning via display-warning

Use tramp--with-startup to defer registration.
Register: method in tramp-methods, default empty host, completion function.
Register: file name predicate + handler via tramp-register-foreign-file-name-handler.
```

### 5.9 Tramp Handler Alist

**Custom MTP handlers** (prefixed `mtp-tramp-handle-`):

| Operation | Handler | CLI Data Source | Module Data Source | Req |
|---|---|---|---|---|
| `copy-file` | `mtp-tramp-handle-copy-file` | `mtp-getfile` / `mtp-sendfile` | `mtp-module-get-file` / `mtp-module-send-file` | FR-004, FR-005 |
| `delete-directory` | `mtp-tramp-handle-delete-directory` | `mtp-delfile` (recursive) | `mtp-module-delete` (recursive) | FR-006 |
| `delete-file` | `mtp-tramp-handle-delete-file` | `mtp-delfile` | `mtp-module-delete` | FR-006 |
| `directory-files-and-attributes` | `mtp-tramp-handle-directory-files-and-attributes` | cache | `mtp-module-list-dir` | FR-003 |
| `file-attributes` | `mtp-tramp-handle-file-attributes` | cache | `mtp-module-resolve-path` | FR-003 |
| `file-executable-p` | `mtp-tramp-handle-file-executable-p` | always nil | always nil | — |
| `file-exists-p` | `mtp-tramp-handle-file-exists-p` | cache | `mtp-module-resolve-path` | FR-003 |
| `file-local-copy` | `mtp-tramp-handle-file-local-copy` | `mtp-getfile` | `mtp-module-get-file` | FR-004 |
| `file-name-all-completions` | `mtp-tramp-handle-file-name-all-completions` | cache | `mtp-module-list-dir` | FR-009 |
| `file-readable-p` | `mtp-tramp-handle-file-readable-p` | same as exists-p | same as exists-p | — |
| `file-system-info` | `mtp-tramp-handle-file-system-info` | connection property | `mtp-module-storage-info` (live) | FR-017 |
| `file-writable-p` | `mtp-tramp-handle-file-writable-p` | always t | always t | — |
| `make-directory` | `mtp-tramp-handle-make-directory` | `mtp-newfolder` | `mtp-module-mkdir` | FR-007 |
| `rename-file` | `mtp-tramp-handle-rename-file` | copy + delete | 3-tier: move -> rename -> copy+delete | FR-008 |
| `write-region` | `mtp-tramp-handle-write-region` | `mtp-sendfile` | `mtp-module-send-file` | FR-005 |

**Tramp default handlers** (`tramp-handle-*`):

`access-file`, `add-name-to-file`, `copy-directory`, `directory-file-name`, `directory-files`, `dired-uncache`, `expand-file-name`, `file-accessible-directory-p`, `file-directory-p`, `file-equal-p`, `file-in-directory-p`, `file-local-name`, `file-modes`, `file-name-as-directory`, `file-name-completion`, `file-name-directory`, `file-name-nondirectory`, `file-newer-than-file-p`, `file-regular-p`, `file-remote-p`, `file-symlink-p`, `file-truename`, `find-backup-file-name`, `insert-directory`, `insert-file-contents`, `load`, `make-auto-save-file-name`, `make-nearby-temp-file`, `set-visited-file-modtime`, `substitute-in-file-name`, `temporary-file-directory`, `unhandled-file-name-directory`, `verify-visited-file-modtime`

Note: `insert-directory` uses default `tramp-handle-insert-directory` which delegates to `ls-lisp`, calling `directory-files-and-attributes` and `file-attributes`. No custom handler needed.

**Ignored operations** (`ignore`):

`dired-compress-file`, `exec-path`, `file-acl`, `file-notify-add-watch`, `file-notify-rm-watch`, `file-notify-valid-p`, `file-ownership-preserved-p`, `file-selinux-context`, `make-process`, `make-symbolic-link`, `process-file`, `set-file-acl`, `set-file-modes`, `set-file-selinux-context`, `set-file-times`, `shell-command`, `start-file-process`, `vc-registered`

### 5.10 File Attributes Format

`file-attributes` returns the standard 11-element list:

```text
(TYPE LINKS UID GID ATIME MTIME CTIME SIZE MODE INODE DEVICE)

File: (nil 1 "mtp" "mtp" MTIME MTIME MTIME SIZE "-rw-r--r--" OBJ-ID 0)
Dir:  (t   1 "mtp" "mtp" MTIME MTIME MTIME 0    "drwxr-xr-x" OBJ-ID 0)
```

- TYPE: `t` for directory, `nil` for regular file (no symlinks on MTP)
- UID/GID: `"mtp"` / `"mtp"` (synthetic)
- Times: all set to object modification time (MTP provides only mtime). Module backend provides real mtime from `LIBMTP_file_t.modificationdate`; CLI backend may return 0 (DA-07).
- MODE: synthetic Unix permission string
- INODE: object handle (unique within session)

### 5.11 Backend Dispatch

`mtp-backend.el` dispatches between module and CLI backends. At load time, attempt `(require 'mtp-module nil t)`. If it succeeds, set `mtp-backend-type` to `module`. Otherwise, `cli`.

```text
defvar mtp-backend-type:
  (if (require 'mtp-module nil t)
      'module
    'cli)
```

Every dispatch call emits a `tramp-message` at verbosity 3:
- `"MTP [module]: list-dir storage=0x10001 parent=0"`
- `"MTP [cli]: calling mtp-files"`

The backend type can be overridden per-call via dynamic binding for testing:
```elisp
(let ((mtp-backend-type 'cli)) ...)
```

**Dispatch table:**

```text
(mtp-backend-detect) -> list of device plists
  module -> (mtp-module-detect)
  cli    -> call-process mtp-detect, parse output

(mtp-backend-open DEVICE) -> device handle or nil
  module -> (mtp-module-open bus devnum) -> user-ptr
  cli    -> nil (no persistent connection)

(mtp-backend-close HANDLE)
  module -> (mtp-module-close handle)
  cli    -> no-op

(mtp-backend-list-dir HANDLE-OR-PROGRAM STORAGE-ID PARENT-ID) -> list of object plists
  module -> (mtp-module-list-dir handle storage-id parent-id)
  cli    -> N/A (CLI has no per-dir listing; uses cached object tree)

(mtp-backend-resolve-path HANDLE-OR-VEC STORAGE-ID PATH) -> object plist or nil
  module -> (mtp-module-resolve-path handle storage-id path)
  cli    -> hash-table lookup in mtp-path-index

(mtp-backend-get-file ...) -> local-path
  module -> (mtp-module-get-file handle object-id local-path)
  cli    -> call-process mtp-getfile

(mtp-backend-send-file ...) -> t or new-object-id
  module -> (mtp-module-send-file handle local-path parent-id storage-id filename)
  cli    -> call-process mtp-sendfile

(mtp-backend-delete-file ...) -> t
  module -> (mtp-module-delete handle object-id)
  cli    -> call-process mtp-delfile

(mtp-backend-make-directory ...) -> t or new-folder-id
  module -> (mtp-module-mkdir handle name parent-id storage-id)
  cli    -> call-process mtp-newfolder

(mtp-backend-rename-file ...)  -> t
  module -> 3-tier with tramp-message logging per tier:
    1. mtp-module-move (MoveObject) - catch file-error on unsupported
    2. mtp-module-rename (SetObjectPropValue) - if same-dir
    3. get-file + send-file + delete (copy+delete fallback)
  cli    -> copy+delete only
```

### 5.12 Module C API

The module is a thin FFI wrapper over libmtp. No business logic, no caching. Each function maps to one or a small chain of libmtp calls. Device handles are Emacs `user-ptr` values wrapping `LIBMTP_mtpdevice_t*` with a GC finalizer that calls `LIBMTP_Release_Device`.

```text
(mtp-module-init) -> t
  Calls LIBMTP_Init(). Idempotent. Called once at load time.

(mtp-module-version) -> string
  Returns LIBMTP_VERSION_STRING. Diagnostic.

(mtp-module-backend-info) -> plist
  Returns (:libmtp-version "1.1.22" :module-api-version 1).

(mtp-module-detect) -> list of device plists
  Calls LIBMTP_Detect_Raw_Devices.
  Each plist: (:manufacturer :model :serial :bus :devnum :vendor-id :product-id)

(mtp-module-open BUS DEVNUM) -> user-ptr (device handle)
  Calls LIBMTP_Open_Raw_Device_Uncached for device at BUS/DEVNUM.
  Returns user-ptr with GC finalizer.
  Signals file-error if device not found or open fails (message includes bus/devnum).

(mtp-module-close HANDLE) -> t
  Calls LIBMTP_Release_Device. Nullifies pointer.
  Safe to call multiple times (no-op after first).

(mtp-module-handle-alive-p HANDLE) -> boolean
  Returns non-nil if internal pointer is non-null.

(mtp-module-storage-info HANDLE) -> list of storage plists
  Calls LIBMTP_Get_Storage.
  Each plist: (:id :description :capacity :free-space)

(mtp-module-list-dir HANDLE STORAGE-ID PARENT-ID) -> list of object plists
  Calls LIBMTP_Get_Files_And_Folders(dev, storage_id, parent_id).
  Each plist: (:id :name :size :type :parent-id :storage-id :mtime)
  :type is 'file or 'dir. :mtime is integer epoch seconds.

(mtp-module-get-file HANDLE OBJECT-ID LOCAL-PATH) -> LOCAL-PATH
  Calls LIBMTP_Get_File_To_File. Signals file-error on failure.

(mtp-module-send-file HANDLE LOCAL-PATH PARENT-ID STORAGE-ID FILENAME) -> integer
  Builds LIBMTP_file_t, calls LIBMTP_Send_File_From_File.
  Returns new object's item_id. Signals file-error on failure.

(mtp-module-delete HANDLE OBJECT-ID) -> t
  Calls LIBMTP_Delete_Object. Signals file-error on failure.

(mtp-module-mkdir HANDLE NAME PARENT-ID STORAGE-ID) -> integer
  Calls LIBMTP_Create_Folder. Returns new folder's object ID.
  Signals file-error if returns 0.

(mtp-module-move HANDLE OBJECT-ID STORAGE-ID NEW-PARENT-ID) -> t
  Calls LIBMTP_Move_Object.
  Signals file-error if unsupported or fails (message includes "MoveObject").

(mtp-module-rename HANDLE OBJECT-ID NEW-NAME IS-DIR) -> t
  Calls LIBMTP_Set_File_Name or LIBMTP_Set_Folder_Name based on IS-DIR.
  Signals file-error on failure.

(mtp-module-get-metadata HANDLE OBJECT-ID) -> object plist
  Calls LIBMTP_Get_Filemetadata.
  Returns (:id :name :size :type :parent-id :storage-id :mtime).
  Signals file-error if not found.

(mtp-module-resolve-path HANDLE STORAGE-ID PATH) -> object plist or nil
  Walks path components from root using LIBMTP_Get_Files_And_Folders
  at each level. Returns final object's plist, or nil if not found.
  STORAGE-ID 0 means search all storages at root level.
```

**Error handling**: Every libmtp call checks return value. On error, retrieves `LIBMTP_Get_Errorstack(dev)`, signals `file-error` with the message, clears error stack.

**Debug levels**: `mtp-module-debug-level` variable (0-9) maps to `LIBMTP_Set_Debug()`. Level 0 = none (default). Level 2+ writes USB traffic to `*Messages*`.

### 5.13 Connection Open Flow

```text
mtp-tramp-maybe-open-connection(VEC):
  1. Extract host from VEC (device identifier, may be empty)
  2. If already connected (dummy process alive): return
  3. Run mtp-backend-detect -> list of devices
  4. If no devices: signal file-error
  5. Resolve host:
     - Empty host + 1 device -> use it
     - Empty host + N devices -> signal error listing available devices
     - Non-empty host -> match against known device names, then raw properties
     - No match -> signal file-error "Device not found: HOST"
  6. Auto-register unknown device in mtp-known-devices
  7. Store device plist as connection property "mtp-device"
  8. Store "mtp-backend-type" as connection property

  CLI path (mtp-backend-type = 'cli):
    9.  Run mtp-backend-list-files -> flat object list
    10. Build object tree (hash: id -> plist) and path index (hash: path -> id)
    11. Store as connection properties

  Module path (mtp-backend-type = 'module):
    9.  mtp-module-open bus devnum -> device handle (user-ptr)
    10. mtp-module-storage-info -> store default storage-id
    11. Store handle as connection property "mtp-device-handle"
    12. NO full file listing, NO object-tree, NO path-index

  Both paths:
    13. Create dummy process via make-pipe-process for connection buffer
    14. Set uid-string = "mtp", gid-string = "mtp"
    15. tramp-message: "MTP [TYPE]: opened device NAME (bus=B dev=D)"
```

**Multi-device capability by backend:** The module backend supports simultaneous access to multiple devices because `mtp-module-open` targets a specific device by bus/devnum. The CLI backend cannot target a specific device (DA-05: CLI tools auto-detect a single device). With the CLI backend and multiple devices connected, step 5 signals an error listing available devices — the user must disconnect one device before connecting to another. Users who upgrade from CLI-only to the module backend gain true simultaneous multi-device access.

---

## 6. Testing & Verification

### 6.1 Verification Chain

Every commit must pass the first three tiers. Tiers 4-6 run locally before release.

| Tier | Target | What | Where | Req |
|---|---|---|---|---|
| 1 | `make compile` | Byte-compile with `byte-compile-error-on-warn` | CI | NFR-011 |
| 2 | `make lint` | `package-lint` + `checkdoc` | CI | NFR-011 |
| 3 | `make test` | ERT batch tests, `cl-letf` mocks on `call-process` | CI | NFR-009 |
| 4 | `make test-integ` | Named daemon + real device, scripted via `emacsclient -e` | Local | NFR-010 |
| 5 | `make check-module` | Load module, call `mtp-module-backend-info`, verify | Local | — |
| 6 | Manual checklist | Multi-device, disconnect/reconnect, edge cases, both backends | Local | NFR-010 |

### 6.2 Init-Directory Isolation

All `make` targets use `--init-directory=$(CURDIR)/dev`. The `dev/init.el` is minimal: disable startup, add project root to `load-path`, require the package. The user's `~/.emacs.d` is never loaded. Same `make test` produces same results on any machine.

### 6.3 Mocking Strategy

The system boundary is `call-process` (CLI tool invocations). Mock at this boundary using `cl-letf`:

```elisp
(cl-letf (((symbol-function 'call-process)
           (lambda (program &rest args)
             (insert fixture-data)
             0)))
  (should (equal (mtp-backend-detect) expected-devices)))
```

For module dispatch testing, use `(let ((mtp-backend-type 'cli)) ...)` to force the CLI path on machines that have the module available.

Fixture data lives in `test/fixtures/`, captured from real device sessions:

| Fixture | Content |
|---|---|
| `test/fixtures/mtp-detect-supernote.txt` | Real `mtp-detect` output from Supernote |
| `test/fixtures/mtp-detect-android.txt` | Real `mtp-detect` output from Android phone |
| `test/fixtures/mtp-detect-multi.txt` | Output with two devices connected |
| `test/fixtures/mtp-detect-none.txt` | Output with no devices |
| `test/fixtures/mtp-files-supernote.txt` | Real `mtp-files` output from Supernote |
| `test/fixtures/mtp-files-empty.txt` | Output from empty device |

### 6.4 Integration Testing

`make test-integ` spins up a throwaway Emacs daemon and drives operations via `emacsclient -e`:

```sh
DAEMON_NAME="mtp-test-$$"
emacs --init-directory="$INIT_DIR" --daemon="$DAEMON_NAME"

# Verify device detection
DEVICES=$(emacsclient -s "$DAEMON_NAME" -e '(length (mtp-devices))')
[ "$DEVICES" -ge "1" ] || fail "No MTP devices detected"

# Verify backend type
BACKEND=$(emacsclient -s "$DAEMON_NAME" -e 'mtp-backend-type')
echo "Backend: $BACKEND"

# Verify Dired browsing
EXISTS=$(emacsclient -s "$DAEMON_NAME" -e '(file-exists-p "/mtp::/")')
[ "$EXISTS" = "t" ] || fail "Root directory not found"

# Verify file download
emacsclient -s "$DAEMON_NAME" -e \
  '(let ((f (file-local-copy "/mtp::/Document/test.pdf")))
     (file-exists-p f))'

# Cleanup
emacsclient -s "$DAEMON_NAME" -e '(kill-emacs)'
```

Requires a connected MTP device. Local-only, not CI.

### 6.5 Unit Test Groups

| Test Group | Covers | Mock Target |
|---|---|---|
| `mtp-test-parse-detect` | `mtp-detect` parsing: single, multi, none, malformed | `call-process` |
| `mtp-test-parse-files` | `mtp-files` parsing: files, dirs, empty, special chars | `call-process` |
| `mtp-test-path-resolve` | Path -> object-ID from cached tree, nesting, nonexistent | Object tree fixture |
| `mtp-test-device-registry` | Auto-registration, name uniqueness, lookup | `mtp-backend-detect` |
| `mtp-test-tramp-attrs` | `file-attributes` returns correct format | Cache fixture |
| `mtp-test-tramp-directory` | `directory-files-and-attributes` returns correct listing | Cache fixture |
| `mtp-test-tramp-completion` | Tab completion: device names, file paths | `mtp-backend-detect`, cache |
| `mtp-test-error-handling` | Missing tools, disconnection, session lock, multi-device | `executable-find`, `call-process` |
| `mtp-test-backend-dispatch` | Backend type detection, forced override, diagnostic info | `mtp-backend-type` binding |

### 6.6 Manual Integration Checklist

| Test | Device | Backend | Pass Criteria |
|---|---|---|---|
| Browse root | Supernote | CLI | Dired shows top-level folders |
| Browse root | Supernote | Module | Dired shows top-level folders |
| Cross-verify listing | Supernote | Both | Same file names and types from both backends |
| Download file | Supernote | Both | PDF copied to local, opens in Emacs |
| Upload file | Supernote | Both | PDF appears on device |
| Delete file | Supernote | Both | File removed, listing updates |
| Create directory | Supernote | Both | Folder created on device |
| Rename file | Supernote | CLI | File renamed (copy+delete) |
| Rename file | Supernote | Module | File renamed (3-tier attempt logged) |
| Tab completion | Supernote | Both | Device names and paths complete |
| Multi-device | Both | Module | Each accessible via own Tramp path simultaneously |
| Disconnect mid-op | Supernote | Both | Clean error, no hang |
| Reconnect | Supernote | Both | Works without restart |
| Backend info | — | Both | `(mtp-backend-info)` returns correct plist |

---

## 7. Distribution & CI

### 7.1 Repository

| Concern | Choice | Req |
|---|---|---|
| Primary repo | Codeberg (Forgejo) | NFR-012 |
| Package archive | MELPA | NFR-012 |
| License | GPL-3.0-or-later | NFR-013 |
| Branch strategy | `main` is release-ready | — |

### 7.2 CI Pipeline

Forgejo Actions, matrix across Emacs 28.2, 29.4, 30.2:

```yaml
name: CI
on: [push, pull_request]
jobs:
  compile:
    runs-on: codeberg-tiny
    strategy:
      matrix:
        emacs: ["28.2-ci", "29.4-ci", "30.2-ci"]
    container:
      image: silex/emacs:${{ matrix.emacs }}
    steps:
      - run: >-
          git clone "${{ github.server_url }}/${{ github.repository }}.git" .
          && git checkout "${{ github.sha }}"
      - run: make compile

  lint:
    runs-on: codeberg-tiny
    container:
      image: silex/emacs:30.2-ci
    steps:
      - run: >-
          git clone "${{ github.server_url }}/${{ github.repository }}.git" .
          && git checkout "${{ github.sha }}"
      - run: make lint

  test:
    runs-on: codeberg-tiny
    strategy:
      matrix:
        emacs: ["28.2-ci", "29.4-ci", "30.2-ci"]
    container:
      image: silex/emacs:${{ matrix.emacs }}
    steps:
      - run: >-
          git clone "${{ github.server_url }}/${{ github.repository }}.git" .
          && git checkout "${{ github.sha }}"
      - run: make test

  module-compile:
    runs-on: codeberg-tiny
    container:
      image: silex/emacs:30.2-ci
    steps:
      - run: >-
          apt-get update && apt-get install -y libmtp-dev pkg-config gcc
      - run: >-
          git clone "${{ github.server_url }}/${{ github.repository }}.git" .
          && git checkout "${{ github.sha }}"
      - run: make module
```

### 7.3 Makefile

```makefile
EMACS    ?= emacs
INIT_DIR := --init-directory=$(CURDIR)/dev
BATCH    := $(EMACS) $(INIT_DIR) --batch

SRCS     := mtp.el mtp-tramp.el mtp-backend.el
TESTS    := test/mtp-test.el

MODULE_SUFFIX := $(shell $(EMACS) --batch --eval \
  '(princ (or module-file-suffix ".so"))' 2>/dev/null)

.PHONY: all compile lint test test-integ module check-module clean

all: compile lint test

compile:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' \
	  -f batch-byte-compile $(SRCS)

lint: lint-package lint-checkdoc

lint-package:
	$(BATCH) -l dev/run-lint.el

lint-checkdoc:
	$(BATCH) --eval "(progn \
	  (require 'checkdoc) \
	  (setq sentence-end-double-space nil) \
	  (let ((warning-count 0)) \
	    (cl-letf (((symbol-function 'lwarn) \
	              (lambda (_type _level msg &rest args) \
	                (message \"%s\" (apply #'format-message msg args)) \
	                (setq warning-count (1+ warning-count))))) \
	      (dolist (f '(\"mtp.el\" \"mtp-tramp.el\" \"mtp-backend.el\")) \
	        (checkdoc-file f)) \
	      (when (> warning-count 0) (kill-emacs 1)))))"

test:
	$(BATCH) -l ert \
	  -l mtp-backend.el -l mtp-tramp.el -l mtp.el \
	  -l $(TESTS) \
	  --eval '(ert-run-tests-batch-and-exit "^mtp-test-")'

test-integ:
	sh test/test-integ.sh

module:
	@if pkg-config --exists libmtp 2>/dev/null; then \
	  echo "Building mtp-module$(MODULE_SUFFIX)..."; \
	  cc -shared -fpic -o mtp-module$(MODULE_SUFFIX) mtp-module.c \
	    $$(pkg-config --cflags --libs libmtp); \
	  echo "Module built: mtp-module$(MODULE_SUFFIX)"; \
	  echo "libmtp version: $$(pkg-config --modversion libmtp)"; \
	else \
	  echo "libmtp not found (pkg-config --exists libmtp failed), skipping module build"; \
	fi

check-module:
	$(BATCH) --eval '(progn \
	  (add-to-list (quote load-path) default-directory) \
	  (require (quote mtp-module)) \
	  (message "Module loaded: %s" (mtp-module-backend-info)))'

clean:
	rm -f *.elc mtp-module$(MODULE_SUFFIX)
```

### 7.4 MELPA Recipe

```elisp
(mtp :fetcher codeberg
     :repo "USER/mtp.el"
     :files ("mtp.el" "mtp-tramp.el" "mtp-backend.el" "mtp-module.el"))
```

Note: `mtp-module.el` (the Elisp loader shim) is included. The compiled module (`mtp-module.dylib`/`.so`) and C source (`mtp-module.c`) are not included in the MELPA package — users who want the module backend compile it locally via `make module`.

### 7.5 Package Quality Gates

| Gate | Tool | Acceptance |
|---|---|---|
| Byte-compiles | `batch-byte-compile` | Zero warnings on 28.2, 29.4, 30.2 |
| Package lint | `package-lint` | Zero errors |
| Checkdoc | `checkdoc` | Zero warnings |
| Tests pass | ERT | All pass on 28.2, 29.4, 30.2 |
| Module compiles | `make module` | Zero warnings; exits 0 or skips cleanly |
| No comments | Manual review | Per NFR-011 / project convention |
| Package header | Manual review | Correct `Package-Requires`, version, URL, keywords |

---

## 8. Implementation Plan

### 8.1 Phase Overview

| Phase | Name | Goal | Reqs Delivered |
|---|---|---|---|
| 1 | Foundation | Package scaffold, backend parsing, Tramp registration | FR-002, FR-016, INT-001, INT-002 |
| 2 | Read Operations | Browse device in Dired, tab completion, file attributes | FR-001, FR-003, FR-009, FR-017 |
| 3 | Write Operations | Upload, delete, mkdir, rename | FR-004, FR-005, FR-006, FR-007, FR-008 |
| 4 | Device Management | Multi-device, known devices, interactive commands | FR-010, FR-011, FR-012, FR-013, FR-014 |
| 5 | Error Handling & Polish | Disconnection, edge cases, test suite hardening | FR-015, NFR-006, NFR-007, NFR-008 |
| 6 | Distribution | MELPA readiness, package lint, CI | NFR-009, NFR-011, NFR-012 |
| 7 | Dynamic Module | libmtp C module, backend dispatch, three-tier rename | FR-008 (full), NFR-004 |

### 8.2 Task Breakdown

> **Spec version note:** Tasks 001–024 were designed under Spec v1.0 (CLI-only architecture). Tasks 025–033 extend the architecture with a dynamic module backend. TASK-030 and TASK-031 refactor outputs of earlier tasks — see "Modified by" annotations on affected tasks. After TASK-030/031 complete, re-validate all earlier tasks' acceptance criteria via TASK-033.

#### Phase 1: Foundation

**TASK-001: Project Scaffolding**
- Depends on: —
- Spec version: 1.0
- Size: S
- Description: Create the repository structure with three source files (`mtp.el`, `mtp-tramp.el`, `mtp-backend.el`), `test/mtp-test.el`, `test/fixtures/` directory, `dev/init.el`, `dev/run-lint.el`, `Makefile`, `COPYING` (GPL-3.0-or-later), `.forgejo/workflows/ci.yml`. Each source file gets its package header, `require` statements, and `provide` form. `mtp.el` defines the `mtp` customization group under `files` and `tramp`, all `defcustom` variables for program names, `mtp-known-devices`, `mtp-default-bookmarks`, and `mtp-default-device`. `dev/init.el` is minimal: disable startup, add project root to `load-path`, require `mtp`. Makefile has `compile`, `lint`, `test`, `test-integ`, `clean` targets using `--init-directory=$(CURDIR)/dev`.
- Files: `mtp.el`, `mtp-tramp.el`, `mtp-backend.el`, `test/mtp-test.el`, `dev/init.el`, `dev/run-lint.el`, `Makefile`, `COPYING`, `.forgejo/workflows/ci.yml`
- Acceptance: `make compile` succeeds with zero warnings. `make lint` passes. `(require 'mtp)` loads without error in batch mode.
- Reqs: NFR-011, NFR-013

**TASK-002: Dependency Check on Load**
- Depends on: TASK-001
- Spec version: 1.0
- Modified by: TASK-030 (relaxed to: fail only when NEITHER module NOR CLI tools are available; module-only or CLI-only both succeed)
- Size: S
- Description: In `mtp-backend.el`, at load time, check that `mtp-detect-program` is available via `executable-find`. If not found, signal an error: `"mtp.el: required program '%s' not found. Install with: brew install libmtp"`. The `(require 'mtp)` chain must fail if the dependency check fails. Add ERT tests that mock `executable-find` to return nil and verify the error is signaled with the correct message, and that mock returning a path allows load to succeed.
- Files: `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: `(require 'mtp)` fails with actionable error when `mtp-detect` is absent. Succeeds when present. Tests pass.
- Reqs: FR-016, NFR-008

**TASK-003: Parse mtp-detect Output**
- Depends on: TASK-002
- Spec version: 1.0
- Modified by: TASK-030 (function renamed to `mtp-backend-detect-cli`, wrapped by dispatch layer)
- Size: M
- Description: Implement `mtp-backend-detect` in `mtp-backend.el`. Calls `mtp-detect-program` via `call-process`, captures stdout, parses it into a list of device plists with keys `:name`, `:model`, `:manufacturer`, `:serial`, `:bus`, `:devnum`, `:storage-id`, `:storage-total`, `:storage-free`. Handle: zero devices (empty list), one device, multiple devices, and malformed output (skip unparseable entries). Use `rx` for regexp patterns. Capture real `mtp-detect` output from the Supernote as test fixture data in `test/fixtures/mtp-detect-supernote.txt`. Add ERT tests mocking `call-process` with fixture data for each case.
- Files: `mtp-backend.el`, `test/mtp-test.el`, `test/fixtures/mtp-detect-*.txt`
- Acceptance: Parses real Supernote `mtp-detect` output correctly. Returns empty list for no devices. Tests pass for all cases.
- Reqs: FR-001, INT-001

**TASK-004: Parse mtp-files Output**
- Depends on: TASK-002
- Spec version: 1.0
- Modified by: TASK-030 (function renamed to `mtp-backend-list-files-cli`, wrapped by dispatch layer)
- Size: M
- Description: Implement `mtp-backend-list-files` in `mtp-backend.el`. Calls `mtp-files-program` via `call-process`, parses output into a flat list of object plists with keys `:id`, `:name`, `:size`, `:type` (`file` or `dir`), `:parent-id`, `:storage-id`, `:mtime`. The `mtp-files` output has entries separated by blank lines, with fields `File ID:`, `Filename:`, `File size N (... KB) bytes`, `Parent ID:`, `Storage ID:`, `Filetype:` (where `Filetype: FOLDER` indicates directory). Note: modification date may be absent in `mtp-files` output (DA-07) — if so, use 0 as placeholder and document. Capture real output in `test/fixtures/mtp-files-supernote.txt`. Add ERT tests for: normal listing, empty device, directory entries, files with spaces, zero-byte files.
- Files: `mtp-backend.el`, `test/mtp-test.el`, `test/fixtures/mtp-files-*.txt`
- Acceptance: Parses real Supernote `mtp-files` output correctly. Object count matches expected. Tests pass.
- Reqs: FR-003, INT-002

**TASK-005: Tramp Method Registration**
- Depends on: TASK-001
- Spec version: 1.0
- Modified by: TASK-031 (handler alist unchanged, but dispatch-aware connection open affects registration context)
- Size: M
- Description: In `mtp-tramp.el`, register the Tramp method. Check `(bound-and-true-p tramp-gvfs-enabled)`: if nil, register as `"mtp"`; if non-nil, register as `"mtpfs"` and emit a warning via `display-warning`. Use `tramp--with-startup` to defer registration. Register: method in `tramp-methods`, default empty host in `tramp-default-host-alist`, completion function via `tramp-set-completion-function`. Define `mtp-tramp-file-name-p` predicate and `mtp-tramp-file-name-handler` dispatch function. Register via `tramp-register-foreign-file-name-handler`. Define the full `mtp-tramp-file-name-handler-alist` with all ~55 operations mapped to custom handlers (stubbed as `ignore` initially), `tramp-handle-*` defaults, or `ignore` per Section 5.9. Add ERT test verifying method is registered and predicate matches `/mtp::/` paths.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: After `(require 'mtp)`, `"mtp"` appears in `tramp-methods`. `(tramp-dissect-file-name "/mtp::/")` returns a valid vector. File name predicate matches MTP paths. Tests pass.
- Reqs: FR-002

#### Phase 2: Read Operations

**TASK-006a: Build Object Tree & Path Index**
- Depends on: TASK-004
- Spec version: 1.0
- Modified by: TASK-031 (object tree/path index only built for CLI backend path; module backend skips this)
- Size: M
- Description: In `mtp-tramp.el`, implement functions to build two hash tables from the flat object list returned by `mtp-backend-list-files`. (1) `mtp-object-tree`: hash-table mapping object-id -> object plist. (2) `mtp-path-index`: hash-table mapping absolute path string -> object-id. Building the path index requires walking parent-id chains: for each object, follow parent-id up to root (parent-id = 0), accumulate path components, join as `"/Component/Subcomponent/filename"`. Root objects (parent-id = 0) map to `"/<name>"`. Handle multiple storage areas (different storage-ids). Return both hash tables. Add ERT tests with a fixture object list representing a realistic directory tree (root with 3 folders, subfolders, files at various depths). Verify all paths resolve correctly, including root level.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Given a flat object list, both hash tables are correctly populated. Every object is reachable by its path. Parent-chain walking handles 10+ levels. Tests pass.
- Reqs: FR-003

**TASK-006b: Path Lookup API**
- Depends on: TASK-006a
- Spec version: 1.0
- Modified by: TASK-031 (lookup functions used only by CLI backend path; module backend uses mtp-module-resolve-path)
- Size: S
- Description: In `mtp-tramp.el`, implement lookup functions that downstream handlers use. `mtp-tramp-resolve-path` (path string -> object plist or nil, using `mtp-path-index`). `mtp-tramp-children` (directory path -> list of child object plists, by finding all objects whose parent-id matches the directory's object-id). `mtp-tramp-object-id` (path -> integer object-id or nil, convenience wrapper). Add ERT tests: resolve existing file, resolve directory, resolve nonexistent path returns nil, children of root, children of subdirectory, children of empty directory.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: All lookup functions return correct results from the hash tables built in TASK-006a. Tests pass.
- Reqs: FR-003, FR-009

**TASK-007: Connection Open**
- Depends on: TASK-003, TASK-005, TASK-006a
- Spec version: 1.0 (acceptance updated in v2.0 to include mtp-backend-type connection property)
- Modified by: TASK-031 (gains module branch: open handle, store storage-id, skip object tree build)
- Size: L
- Description: Implement `mtp-tramp-maybe-open-connection` in `mtp-tramp.el` following the flow in Section 5.13. This is the most complex function in the package — it bridges Tramp's connection lifecycle expectations with MTP's connectionless CLI model. Key steps: (1) check if already connected (dummy process alive), return early if so; (2) call `mtp-backend-detect`; (3) resolve host from Tramp filename vector — empty host with one device = auto-detect, empty with multiple = error listing devices, named host = match against known devices then raw properties; (4) auto-register unknown device in `mtp-known-devices` (delegate to `mtp-device-register` in `mtp.el`); (5) call `mtp-backend-list-files` and build object tree/path index via TASK-006a functions; (6) store device plist and hash tables as connection properties; (7) create dummy process via `make-pipe-process` for the Tramp connection buffer; (8) set `"uid-string"` and `"gid-string"` connection properties to `"mtp"`. Store `"mtp-backend-type"` as connection property. Signal `file-error` if no devices or host doesn't match. Handle `non-essential` binding (completion contexts should not trigger full connection). Add ERT tests mocking backend functions for: single device auto-detect, no devices error, host resolution by name.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Accessing `/mtp::/` with one device connected populates connection properties and cache. No device = error. Named host resolves correctly. Dummy process is alive. `(tramp-get-connection-property vec "mtp-backend-type")` returns `cli`. Tests pass.
- Reqs: FR-001, FR-002, FR-010

**TASK-008: File Attribute & Directory Handlers**
- Depends on: TASK-006b, TASK-007
- Spec version: 1.0
- Modified by: TASK-031 (handlers gain module code path branching on mtp-backend-type)
- Size: M
- Description: Implement all cache-reading Tramp handlers in `mtp-tramp.el`. `mtp-tramp-handle-file-attributes`: calls `mtp-tramp-maybe-open-connection`, looks up localname in path index, returns 11-element list per Section 5.10. `mtp-tramp-handle-file-exists-p`: path index lookup, returns t/nil. `mtp-tramp-handle-directory-files-and-attributes`: calls `mtp-tramp-children` for the directory, returns `((NAME . ATTRS) ...)` list, includes `.` and `..`, respects MATCH regexp and NOSORT. `mtp-tramp-handle-file-readable-p`: delegates to exists-p. `mtp-tramp-handle-file-writable-p`: always t. `mtp-tramp-handle-file-executable-p`: always nil. Wire all into the handler alist (replace stubs from TASK-005). Note: `insert-directory` uses default `tramp-handle-insert-directory` (delegates to `ls-lisp`) — no custom handler needed. Add ERT tests for each handler with fixture cache data.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: `(file-exists-p "/mtp::/Document/")` returns t with mocked backend. `(file-attributes "/mtp::/file.pdf")` returns correctly shaped list. `(directory-files-and-attributes "/mtp::/")` returns all root entries. Opening `/mtp::/` in Dired renders via default insert-directory. Tests pass.
- Reqs: FR-003

**TASK-009: File Download (file-local-copy)**
- Depends on: TASK-007
- Spec version: 1.0
- Modified by: TASK-030 (backend function renamed to mtp-backend-get-file-cli, wrapped by dispatch), TASK-031 (handler gains module code path)
- Size: M
- Description: Implement `mtp-backend-get-file` in `mtp-backend.el` and `mtp-tramp-handle-file-local-copy` in `mtp-tramp.el`. Backend: calls `mtp-getfile-program` via `call-process` with args `(object-id local-path)`. On non-zero exit, signal `file-error` with stderr contents. On success, return local path. Tramp handler: calls `mtp-tramp-maybe-open-connection`, resolves path to object ID via `mtp-tramp-object-id`, creates temp file via `tramp-make-tramp-temp-file`, calls `mtp-backend-get-file`, returns local temp path. Use `tramp-message` for progress reporting. This enables `insert-file-contents` (via default handler calling `file-local-copy`) and thus opening device files in Emacs buffers. Add ERT tests mocking `call-process` for success and failure.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: `(find-file "/mtp::/Document/test.pdf")` downloads to temp and opens (mocked backend). Error on nonexistent file. Tests pass.
- Reqs: FR-004, INT-003

**TASK-010: Tab Completion**
- Depends on: TASK-003, TASK-007, TASK-008
- Spec version: 1.0
- Modified by: TASK-031 (completion handler gains module code path using mtp-module-list-dir)
- Size: M
- Description: Implement device name completion and path completion. Device names: `mtp-tramp-parse-device-names` calls `mtp-backend-detect`, returns `((nil "Supernote_A5_X") (nil "Pixel_7") ...)` format for `tramp-set-completion-function`. Names come from known-devices registry (`:name`) for registered devices, or generated model names for unregistered ones. Path completion: `mtp-tramp-handle-file-name-all-completions` returns matching filenames from cached directory listing. Append `/` to directory names. Handle empty directory. Add ERT tests: TAB after `/mtp:` returns device names, TAB after `/mtp:device:/` returns root contents, TAB after `/mtp:device:/Document/` returns subdirectory contents.
- Files: `mtp-tramp.el`, `mtp.el`, `test/mtp-test.el`
- Acceptance: Device name completion works. Path completion works at all directory levels. Tests pass.
- Reqs: FR-009

**TASK-011: File System Info**
- Depends on: TASK-007
- Spec version: 1.0
- Modified by: TASK-031 (module backend calls mtp-module-storage-info for live query instead of cached connection property)
- Size: S
- Description: Implement `mtp-tramp-handle-file-system-info` in `mtp-tramp.el`. Returns `(TOTAL FREE AVAIL)` from the device plist stored as connection property (`:storage-total`, `:storage-free`). AVAIL = FREE.
- Files: `mtp-tramp.el`
- Acceptance: Dired mode line shows storage info for MTP directories.
- Reqs: FR-017

#### Phase 3: Write Operations

**TASK-012: File Upload (write-region & copy-file to device)**
- Depends on: TASK-009
- Spec version: 1.0
- Modified by: TASK-030 (backend function renamed to mtp-backend-send-file-cli, wrapped by dispatch), TASK-031 (handlers gain module code path)
- Size: M
- Description: Implement `mtp-backend-send-file` in `mtp-backend.el` and `mtp-tramp-handle-write-region` in `mtp-tramp.el`. Backend: calls `mtp-sendfile-program` with args `(local-path parent-id storage-id)` via `call-process`. Signal `file-error` on non-zero exit. Tramp handler: write region to temp file, resolve destination parent directory to object ID and storage ID, call `mtp-backend-send-file`, then invalidate cache: flush Tramp file properties for parent directory, re-run `mtp-backend-list-files`, rebuild object tree and path index. Also wire `mtp-tramp-handle-copy-file` for the local-to-device direction (call `mtp-backend-send-file` directly when source is local and dest is MTP). Add ERT tests for upload success and failure.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: `(write-region ... "/mtp::/Document/new.txt")` calls sendfile with correct args. `(copy-file "local.pdf" "/mtp::/Document/")` works. Cache is rebuilt after write. Tests pass.
- Reqs: FR-005, INT-004

**TASK-013: File Deletion**
- Depends on: TASK-007
- Spec version: 1.0
- Modified by: TASK-030 (backend function renamed to mtp-backend-delete-file-cli, wrapped by dispatch), TASK-031 (handlers gain module code path)
- Size: M
- Description: Implement `mtp-backend-delete-file` in `mtp-backend.el` and `mtp-tramp-handle-delete-file` / `mtp-tramp-handle-delete-directory` in `mtp-tramp.el`. Backend: calls `mtp-delfile-program` with object ID. Tramp `delete-file` handler: resolve path to ID, call backend delete, invalidate cache (full re-fetch + rebuild). Tramp `delete-directory` handler: if RECURSIVE flag, collect all descendant objects depth-first from the object tree, delete each via backend, then delete the directory itself. Signal `file-error` if object doesn't exist. Add ERT tests for: single file, empty dir, recursive dir, nonexistent object.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Dired `D` on a file deletes it. Recursive directory deletion works. Error on nonexistent. Tests pass.
- Reqs: FR-006, INT-005

**TASK-014: Directory Creation**
- Depends on: TASK-007
- Spec version: 1.0
- Modified by: TASK-030 (backend function renamed to mtp-backend-make-directory-cli, wrapped by dispatch), TASK-031 (handler gains module code path)
- Size: S
- Description: Implement `mtp-backend-make-directory` in `mtp-backend.el` and `mtp-tramp-handle-make-directory` in `mtp-tramp.el`. Backend: calls `mtp-newfolder-program` with args `(name parent-id storage-id)`. Tramp handler: resolve parent path to object ID and storage ID, call backend, invalidate cache. With PARENTS flag: walk path components, creating each missing intermediate directory. Signal `file-error` if parent doesn't exist (without PARENTS) or name already exists. Add ERT tests.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Dired `+` creates a directory on device. Nested creation with PARENTS works. Tests pass.
- Reqs: FR-007, INT-006

**TASK-015: File Rename/Move**
- Depends on: TASK-012, TASK-013
- Spec version: 1.0 (description updated in v2.0 to reference module backend)
- Modified by: TASK-030 (backend function renamed to mtp-backend-rename-file-cli, wrapped by dispatch with three-tier strategy for module)
- Size: M
- Description: Implement `mtp-backend-rename-file` in `mtp-backend.el` and `mtp-tramp-handle-rename-file` in `mtp-tramp.el`. Backend (CLI implementation): download source via `mtp-backend-get-file` to temp, upload to destination parent via `mtp-backend-send-file`, delete source via `mtp-backend-delete-file`, clean up temp file. The backend interface (`mtp-backend-rename-file DEVICE SOURCE-ID DEST-PARENT-ID DEST-STORAGE-ID NEW-NAME`) is designed so the module backend can implement MoveObject or SetObjectPropValue without changing the Tramp handler. Tramp handler: resolve source and destination paths, call backend rename, invalidate cache. Handle cross-device rename (MTP-to-local or local-to-MTP) by delegating to copy+delete at the Tramp level. Add ERT tests for: same-dir rename, cross-dir move, cross-device.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Dired `R` renames a file. Moving between directories works. Tests pass.
- Reqs: FR-008

**TASK-016: copy-file (All Directions)**
- Depends on: TASK-009, TASK-012
- Spec version: 1.0
- Modified by: TASK-031 (copy-file handler gains module code path for all directions)
- Size: S
- Description: Complete `mtp-tramp-handle-copy-file` to handle all direction combinations. Device-to-local: call `mtp-backend-get-file` with destination path. Local-to-device: handled by TASK-012. Device-to-device (same or different device): download to temp, upload to destination. Respect KEEP-DATE argument by setting local file mtime after download. Signal `file-already-exists` if destination exists and OK-IF-ALREADY-EXISTS is nil.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: All copy directions work. Already-exists error fires correctly. Tests pass.
- Reqs: FR-004, FR-005

#### Phase 4: Device Management

**TASK-017: Known Devices Registry**
- Depends on: TASK-003, TASK-007
- Spec version: 1.0
- Modified by: TASK-031 (device registration unchanged, but connection open now stores backend type)
- Size: M
- Description: Implement the known-devices auto-registration in `mtp.el`. Provide `mtp-device-register` (called from `mtp-tramp-maybe-open-connection`): when `mtp-backend-detect` returns a device whose serial is not in `mtp-known-devices`, generate a name from the model (spaces -> underscores), ensure uniqueness by appending `_2`, `_3` etc., add entry, persist via `customize-save-variable`. Provide `mtp-device-name` (serial -> user-facing name). Provide `mtp-resolve-device-name` (user-facing name -> serial). Wire into `mtp-tramp-maybe-open-connection` host resolution: match host first against known device names, then against raw device properties. Add ERT tests for: auto-registration, name uniqueness, name lookup, host resolution.
- Files: `mtp.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: First connection to a new device adds it to `mtp-known-devices`. User-assigned names resolve correctly in Tramp paths. Name collisions get numeric suffixes. Tests pass.
- Reqs: FR-010

**TASK-018: mtp-browse and mtp-jump Commands**
- Depends on: TASK-008, TASK-017
- Spec version: 1.0
- Size: S
- Description: Implement `mtp-browse` and `mtp-jump` in `mtp.el` as `interactive` commands. Both share device resolution logic: (1) call `mtp-backend-detect`, (2) if one device use it, if multiple prompt via `completing-read` over known device names, (3) `C-u` prefix always prompts, (4) no devices signals `user-error`. `mtp-browse` opens Dired at `/mtp:NAME:/PATH` (PATH defaults to `"/"`). `mtp-jump` resolves per-device bookmarks (from `mtp-known-devices` `:bookmarks`, falling back to `mtp-default-bookmarks`), presents via `completing-read`, then opens Dired at the selected path. Extract shared device-selection logic into a private helper. Add autoload cookies.
- Files: `mtp.el`
- Acceptance: `M-x mtp-browse` opens Dired for single device. Prompts with multiple. Error with none. `M-x mtp-jump` shows bookmarks, opens selected path. Per-device bookmarks override defaults.
- Reqs: FR-011, FR-013

**TASK-019: mtp-list-devices Command**
- Depends on: TASK-003, TASK-017
- Spec version: 1.0
- Size: M
- Description: Implement `mtp-list-devices` in `mtp.el`. Create or reuse `*MTP Devices*` buffer. Define `mtp-devices-mode` deriving from `special-mode` with keymap: `RET` -> `mtp-devices-browse` (read device from button at point, call `mtp-browse`), `g` -> `mtp-devices-refresh` (re-detect, repopulate buffer), `d` -> `mtp-devices-disconnect`. Populate buffer with device entries: model, manufacturer, serial, storage as human-readable string (e.g. "5.2 GB / 32.0 GB"), bus location. Use `insert-text-button` for each entry with device plist as button data. When no devices: insert informative message. Add autoload cookie.
- Files: `mtp.el`
- Acceptance: `M-x mtp-list-devices` shows formatted buffer. RET opens Dired. `g` refreshes. Informative message with no devices.
- Reqs: FR-012

**TASK-020: mtp-disconnect Command**
- Depends on: TASK-007
- Spec version: 1.0
- Modified by: TASK-031 (disconnect gains mtp-module-close call for module backend)
- Size: S
- Description: Implement `mtp-disconnect` in `mtp.el`. Flush all Tramp connection properties for the device via `tramp-flush-connection-properties`. Flush file properties via `tramp-flush-directory-properties` for the device root. Kill the dummy connection process. If DEVICE not specified and multiple connected, prompt via `completing-read`. Already disconnected = no-op. Add autoload cookie.
- Files: `mtp.el`
- Acceptance: After disconnect, next access re-detects device and re-fetches file listing. No error on double-disconnect.
- Reqs: FR-014

#### Phase 5: Error Handling & Polish

**TASK-021: Device Disconnection Handling**
- Depends on: TASK-007, TASK-009, TASK-012
- Spec version: 1.0
- Size: M
- Description: Harden all backend functions in `mtp-backend.el` for device disconnection. When `call-process` returns non-zero and stderr contains device-not-found or USB error indicators: signal `file-error` with message `"MTP device disconnected: DEVICE-NAME"`. After signaling, flush connection properties so subsequent access attempts reconnection. Wrap CLI calls with `with-timeout` to prevent indefinite blocking on stalled USB bus. Add ERT tests simulating disconnection (mock `call-process` returning error with device-error stderr).
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Simulated disconnection produces clean error. No hang. Reconnection works. Tests pass.
- Reqs: FR-015, NFR-006

**TASK-022: MTP Session Lock Detection**
- Depends on: TASK-003
- Spec version: 1.0
- Size: S
- Description: When `mtp-backend-detect` or any CLI tool signals the device is locked (stderr contains "LIBMTP PANIC", "PTP_ERROR_IO", or similar), signal `file-error` with message: `"MTP device is in use by another application. Close OpenMTP or Android File Transfer and try again."` Add ERT test with fixture stderr output.
- Files: `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: Clear, actionable error when another app holds MTP session. Tests pass.
- Reqs: NFR-007, NFR-008

**TASK-023: Edge Case Hardening**
- Depends on: TASK-008, TASK-012, TASK-013, TASK-014, TASK-015
- Spec version: 1.0
- Size: M
- Description: Review and harden edge cases. (1) Files with special characters (spaces, unicode, quotes) — proper quoting in CLI args. (2) Zero-byte files — download/upload handles them. (3) Empty directories — listing returns `.` and `..` only. (4) Deep nesting — path resolution handles 10+ levels. (5) Storage full on upload — parse stderr, signal with actionable message. (6) Very long filenames. Add ERT tests for each.
- Files: `mtp-tramp.el`, `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: All edge case tests pass.
- Reqs: NFR-008

#### Phase 6: Distribution

**TASK-024: Package Lint, Checkdoc & CI Finalization**
- Depends on: TASK-020
- Spec version: 1.0
- Modified by: TASK-032 (CI gains module-compile job, Makefile gains module/check-module targets, mtp-module.el added to lint/compile)
- Size: S
- Description: Finalize all three source files with correct package headers. `mtp.el` is the main file with full header: `Package-Requires: ((emacs "28.1"))`, version, author, URL (Codeberg), keywords `(comm files hardware)`, commentary section, autoload cookies on all four interactive commands and `mtp-devices`. `mtp-tramp.el` and `mtp-backend.el` get minimal headers. Finalize `.forgejo/workflows/ci.yml` and `Makefile`. Finalize `dev/run-lint.el` (package-lint runner, no shorthand handling needed). Verify `make compile`, `make lint`, `make test` all pass. Verify CI runs green on Codeberg across Emacs 28.2, 29.4, 30.2.
- Files: `mtp.el`, `mtp-tramp.el`, `mtp-backend.el`, `.forgejo/workflows/ci.yml`, `Makefile`, `dev/run-lint.el`
- Acceptance: All CI jobs pass on all three Emacs versions. `package-lint` and `checkdoc` report zero issues. `package-install-file` installs cleanly.
- Reqs: NFR-009, NFR-011, NFR-012

#### Phase 7: Dynamic Module

**TASK-025: Module C Source — Scaffolding & Init**
- Depends on: —
- Spec version: 2.0
- Size: M
- Description: Create `mtp-module.c` with Emacs module boilerplate. Implement `emacs_module_init` that registers all function symbols. Implement `mtp-module-init` (calls `LIBMTP_Init`), `mtp-module-version` (returns `LIBMTP_VERSION_STRING`), and `mtp-module-backend-info` (returns plist with `:libmtp-version` and `:module-api-version`). Add `GPL_COMPATIBLE` declaration. Add `make module` target to Makefile: conditional on `pkg-config --exists libmtp`, prints linked libmtp version and module suffix to stdout on success, prints "libmtp not found, skipping" and exits 0 on absence. Add `make check-module` target that loads the module in batch Emacs and calls `mtp-module-backend-info`. Add `.gitignore` entries for `*.dylib` and `*.so`.
- Files: `mtp-module.c`, `Makefile`, `.gitignore`
- Acceptance: `make module` compiles without warnings and prints linked libmtp version. `make module` on a system without libmtp-dev exits 0 with skip message. `make check-module` loads module and prints backend info. `(module-load "mtp-module.dylib")` succeeds. `(mtp-module-init)` returns t. `(mtp-module-version)` returns a non-empty string. `(mtp-module-backend-info)` returns a plist with `:libmtp-version` and `:module-api-version`. `(featurep 'mtp-module)` returns t after load.
- Reqs: NFR-003

**TASK-026: Module — Device Detection & Open/Close**
- Depends on: TASK-025
- Spec version: 2.0
- Size: M
- Description: Implement `mtp-module-detect`, `mtp-module-open`, `mtp-module-close`, `mtp-module-handle-alive-p`, and `mtp-module-storage-info`. `mtp-module-detect` calls `LIBMTP_Detect_Raw_Devices`, converts to list of plists. `mtp-module-open` takes bus and devnum integers, iterates raw devices to find the match, calls `LIBMTP_Open_Raw_Device_Uncached`, returns a `user-ptr` with a finalizer that calls `LIBMTP_Release_Device` and nullifies the pointer. `mtp-module-handle-alive-p` checks if the internal pointer is non-null. `mtp-module-close` calls `LIBMTP_Release_Device` and nullifies (safe to call multiple times). `mtp-module-storage-info` calls `LIBMTP_Get_Storage` and walks the linked list. Implement `mtp-module-debug-level` (integer 0-9, maps to `LIBMTP_Set_Debug`). Add ERT tests: detect returns structurally valid plists (every plist has all required keys, no nils for required fields), open with nonexistent bus/devnum signals `file-error` with message containing the bus/devnum, `handle-alive-p` returns nil after close, `handle-alive-p` returns nil after `(garbage-collect)` collects an unreferenced handle. Cross-verify test (integration, requires device): `mtp-module-detect` and CLI `mtp-backend-detect` return the same `:manufacturer`, `:model`, `:serial` values.
- Files: `mtp-module.c`, `test/mtp-test.el`
- Acceptance: Detection returns structurally valid plists. Open/close lifecycle works. `handle-alive-p` correctly reflects connection state. Cross-verification test passes with connected device. Error messages include identifying details (bus/devnum). Tests pass.
- Reqs: FR-001

**TASK-027: Module — Directory Listing & Path Resolution**
- Depends on: TASK-026
- Spec version: 2.0
- Size: L
- Description: Implement `mtp-module-list-dir`, `mtp-module-resolve-path`, and `mtp-module-get-metadata`. `list-dir` calls `LIBMTP_Get_Files_And_Folders(dev, storage_id, parent_id)`, walks the linked list, converts each `LIBMTP_file_t` to an Elisp plist, frees the C structs. `resolve-path` splits path on `/`, starts at parent_id=0, for each component calls `LIBMTP_Get_Files_And_Folders` and scans for the matching name. When storage_id is 0, searches all storages at root level. `get-metadata` calls `LIBMTP_Get_Filemetadata`. Add ERT tests (integration, requires device): every object plist returned by `list-dir` has all 7 keys present and correctly typed (`:id` integer, `:name` string, `:size` integer >= 0, `:type` symbol, `:parent-id` integer, `:storage-id` integer, `:mtime` integer). Cross-verify: list root via module and via CLI, assert same set of names and types; exclude `:mtime` from comparison (module provides real mtime from `LIBMTP_file_t.modificationdate`; CLI may return 0 per DA-07). `resolve-path` for `/` returns nil, for `/Document` returns plist with `:type 'dir`, for nonexistent returns nil (not an error). Round-trip consistency: for every object returned by `list-dir` at root, construct path as `"/<name>"` and `resolve-path` it back — `:id` must match. Log elapsed time of `list-dir` via `tramp-message` at verbosity 5.
- Files: `mtp-module.c`, `test/mtp-test.el`
- Acceptance: Plist schema validation passes. Cross-verify against CLI passes. Resolve-path round-trips are consistent. Nonexistent paths return nil. Tests pass.
- Reqs: FR-003, FR-009

**TASK-028: Module — File Transfer (Get/Send)**
- Depends on: TASK-027
- Spec version: 2.0
- Size: M
- Description: Implement `mtp-module-get-file` and `mtp-module-send-file`. Get calls `LIBMTP_Get_File_To_File(dev, object_id, path, NULL, NULL)`. Send builds a `LIBMTP_file_t` struct (filename from FILENAME arg, parent_id, storage_id, filesize from `stat(LOCAL-PATH)`), calls `LIBMTP_Send_File_From_File`, returns new object's `item_id`. Both check return codes and signal `file-error` with error stack message on failure; error message includes the object-id or parent-id that was involved. Add ERT tests (integration, requires device): integrity check — send a test file, use `mtp-module-get-metadata` on returned object ID to verify `:name` matches filename and `:size` matches local file size, get it back to different local path, compare file sizes via `file-attribute-size`, compare SHA-256 hashes via `secure-hash`. Zero-byte file round-trip: send empty file, get back, verify size 0. After `get-file`, local file exists and size matches `:size` from `get-metadata`. Error cases: `get-file` with bogus object ID signals `file-error` whose message contains the object ID; `send-file` to nonexistent parent ID signals `file-error` whose message contains the parent ID.
- Files: `mtp-module.c`, `test/mtp-test.el`
- Acceptance: SHA-256 integrity check passes on round-trip. Zero-byte round-trip succeeds. Post-send metadata verification passes. Error messages include identifying details. Tests pass.
- Reqs: FR-004, FR-005

**TASK-029: Module — Delete, Mkdir, Move, Rename**
- Depends on: TASK-027
- Spec version: 2.0
- Size: M
- Description: Implement `mtp-module-delete` (`LIBMTP_Delete_Object`), `mtp-module-mkdir` (`LIBMTP_Create_Folder`, returns new ID), `mtp-module-move` (`LIBMTP_Move_Object`), `mtp-module-rename` (`LIBMTP_Set_File_Name` / `LIBMTP_Set_Folder_Name` based on `is-dir` flag). Move and rename signal `file-error` on unsupported operations; move error message includes "MoveObject" or "not supported" so callers can distinguish from I/O errors. Add ERT tests (integration, requires device): verify-after-mutate pattern for all operations. Mkdir: `mtp-module-list-dir` on parent must include entry with `:name` matching and `:type 'dir` after mkdir. Delete: `list-dir` on parent must NOT include the deleted name after delete. Rename: `mtp-module-get-metadata` with same object ID returns `:name` equal to new name. Move: `get-metadata` with same object ID returns `:parent-id` equal to new parent. Full lifecycle test: mkdir, verify present, delete, verify gone. `mtp-module-move` on device that doesn't support MoveObject signals `file-error` with identifiable message.
- Files: `mtp-module.c`, `test/mtp-test.el`
- Acceptance: All verify-after-mutate checks pass. Full lifecycle test (create/verify/delete/verify) passes. Move error is distinguishable from I/O error. Tests pass.
- Reqs: FR-006, FR-007, FR-008

**TASK-030: Backend Dispatch Layer**
- Depends on: TASK-029
- Spec version: 2.0
- Size: M
- Description: Refactor `mtp-backend.el` to dispatch between module and CLI. Add `mtp-backend-type` variable set at load time based on `(require 'mtp-module nil t)`. Rename existing CLI functions with internal `-cli` suffix. Create dispatch functions that branch on `mtp-backend-type` and emit `tramp-message` at verbosity 3 for every dispatch (e.g., "MTP [module]: list-dir storage=0x10001 parent=0"). For the module path, device handle is retrieved from Tramp connection property `"mtp-device-handle"`. Implement `mtp-backend-info` diagnostic function returning `(:type module :libmtp-version ...)` or `(:type cli :programs ...)`. The rename dispatch implements the three-tier strategy for module (move -> rename -> copy+delete) with `tramp-message` logging per tier attempted (e.g., "MTP rename: MoveObject succeeded" or "MTP rename: MoveObject unsupported, trying SetObjectPropValue" or "MTP rename: fallback to copy+delete"). Support forced override via `(let ((mtp-backend-type 'cli)) ...)` for testing. All existing callers in `mtp-tramp.el` continue calling the same `mtp-backend-*` functions unchanged. Relax load-time dependency check (TASK-002): signal error only when both `mtp-module` is unavailable AND `mtp-detect-program` is not found via `executable-find`; if either backend is available, load succeeds. This supports Linux users who install `libmtp-dev` (for the module) without `mtp-tools` (CLI). Add ERT tests: `mtp-backend-type` is `module` when module loaded, `cli` otherwise. `mtp-backend-info` returns valid plist. Forced override via dynamic binding works. Both backend paths exercised in dispatch tests. Dependency check passes with module-only, CLI-only, or both.
- Files: `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: `M-x describe-variable mtp-backend-type` shows active backend. `(mtp-backend-info)` returns correct diagnostic plist. Dispatch logs visible in `*debug tramp/mtp*`. Forced override works for testing both paths. Three-tier rename logs each attempted tier. All existing CLI tests still pass unchanged. Load succeeds with module-only (no CLI tools on PATH). Load succeeds with CLI-only (no module). Load fails with actionable error when neither is available. Tests pass.
- Reqs: FR-008, FR-016, DD-01

**TASK-031: Tramp Handlers — Module Path**
- Depends on: TASK-030
- Spec version: 2.0
- Size: L
- Description: Update `mtp-tramp-maybe-open-connection` to handle module backend: detect -> open -> store handle and storage-id as connection properties, skip full file listing, store `"mtp-backend-type"` as `module` in connection properties. Update `mtp-tramp-handle-file-attributes`, `file-exists-p`, `directory-files-and-attributes`, `file-name-all-completions` to use `mtp-module-resolve-path` and `mtp-module-list-dir` when backend is module. Update `file-local-copy`, `write-region`, `copy-file`, `delete-file`, `delete-directory`, `make-directory`, `rename-file` to use module functions via dispatch layer. Update `file-system-info` to call `mtp-module-storage-info` (live device query) for module backend. Update `mtp-disconnect` to call `mtp-module-close` on the device handle and log closure. The CLI code path is untouched — all existing handlers still work when `mtp-backend-type` is `cli`. Connection open logs: "MTP [module]: opened device NAME (bus=B dev=D) handle=<user-ptr>". Disconnection logs: "MTP [module]: released device handle". Add ERT tests for module code path with mocked module functions. Integration tests (requires device): write-then-read verification — `write-region` to device, then `file-exists-p` returns t, `file-attributes` returns non-nil with correct size. Cross-backend verification (integration): `(directory-files-and-attributes "/mtp:dev:/")` via module, then forced CLI via `(let ((mtp-backend-type 'cli)) ...)`, compare returned file names and types.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Full Dired browsing, copy, delete, rename cycle works via module backend. `(tramp-get-connection-property vec "mtp-backend-type")` returns `module`. Connection/disconnection messages visible in tramp debug buffer. Write-then-read verification passes. Cross-backend verification (same file names from both backends) passes. Existing CLI tests still pass. `make all` green.
- Reqs: FR-003, FR-004, FR-005, FR-006, FR-007, FR-008, FR-009

**TASK-032: Module Build Integration & CI**
- Depends on: TASK-031
- Spec version: 2.0
- Size: S
- Description: Finalize `make module` target with proper `pkg-config` detection, platform-specific suffix (via `module-file-suffix`), and conditional execution. Add `make check-module` target. CI `module-compile` job: install `libmtp-dev` and `pkg-config`, run `make module`, then `make check-module`. Create `mtp-module.el` loader shim that determines the correct path via `load-file-name` and `module-file-suffix`, calls `module-load`, provides `'mtp-module`. On load failure, logs the exact path attempted and the error message (not just "module not available"). Add `mtp-module.el` to checkdoc and compile targets. Add `mtp-module.c` and `mtp-module.el` to file structure documentation.
- Files: `Makefile`, `mtp-module.el`, `.forgejo/workflows/ci.yml`
- Acceptance: `make module` builds cleanly on macOS. `make module` exits 0 with skip message on systems without libmtp. `make check-module` loads module and prints backend info. CI `module-compile` job passes. `(require 'mtp-module)` loads the compiled module. `(require 'mtp-module nil t)` returns nil gracefully when module not compiled. `make compile` and `make lint` pass with `mtp-module.el` included.
- Reqs: NFR-012

**TASK-033: Post-Refactor CLI Regression Validation**
- Depends on: TASK-031
- Spec version: 2.0
- Size: M
- Description: Re-verify all completed task acceptance criteria under the refactored codebase with `mtp-backend-type` forced to `cli`. This catches any regression introduced by the dispatch refactor in TASK-030 and the handler updates in TASK-031. Run every existing ERT test. Additionally, for each handler modified in TASK-031, run it once with `(let ((mtp-backend-type 'cli)) ...)` and once with `(let ((mtp-backend-type 'module)) ...)` (mocked) to confirm both paths reach the correct backend function. Verify `make all` passes. Verify no existing test had its assertion silently widened or weakened during the refactor.
- Files: `test/mtp-test.el`
- Acceptance: Every ERT test from TASK-003, 004, 007, 008, 009, 010, 012, 013, 014, 015 passes unmodified. New forced-backend tests pass for both `cli` and `module`. `make all` green. No test was deleted or had assertions removed during the refactor.
- Reqs: NFR-009

### 8.3 Dependency Graph

```text
CLI TRACK (Phases 1-6):

TASK-001 ──► TASK-002 ──► TASK-003 ──────────────────────────────┐
    │            │              │                                  │
    │            └──► TASK-004 ──► TASK-006a ──► TASK-006b        │
    │                                  │            │             │
    └──► TASK-005 ─────────────────────┼────────────┘             │
                                       │                          │
                    TASK-003 + TASK-005 + TASK-006a                │
                                       │                          │
                                  TASK-007 (L) ──────────────┐    │
                                       │                     │    │
                              TASK-006b + TASK-007            │    │
                                       │                     │    │
                                  TASK-008 (M)               │    │
                                       │                     │    │
                        TASK-003 + TASK-007 + TASK-008        │    │
                                       │                     │    │
                                  TASK-010                   │    │
                                                             │    │
                                  TASK-007                   │    │
                                       │                     │    │
                                  TASK-009 (M) ──────┐       │    │
                                       │             │       │    │
                                  TASK-011 (S)       │       │    │
                                                     │       │    │
                                  TASK-009            │       │    │
                                       │             │       │    │
                                  TASK-012 ──────────┼───┐   │    │
                                                     │   │   │    │
                                  TASK-007            │   │   │    │
                                       │             │   │   │    │
                                  TASK-013            │   │   │    │
                                  TASK-014            │   │   │    │
                                                     │   │   │    │
                              TASK-012 + TASK-013     │   │   │    │
                                       │             │   │   │    │
                                  TASK-015            │   │   │    │
                                                     │   │   │    │
                              TASK-009 + TASK-012     │   │   │    │
                                       │             │   │   │    │
                                  TASK-016            │   │   │    │
                                                     │   │   │    │
                              TASK-003 + TASK-007     │   │   │    │
                                       │             │   │   │    │
                                  TASK-017 ──────┐   │   │   │    │
                                       │         │   │   │   │    │
                              TASK-008 + TASK-017 │   │   │   │    │
                                       │         │   │   │   │    │
                                  TASK-018       │   │   │   │    │
                                                 │   │   │   │    │
                              TASK-003 + TASK-017│   │   │   │    │
                                       │         │   │   │   │    │
                                  TASK-019       │   │   │   │    │
                                                 │   │   │   │    │
                                  TASK-007       │   │   │   │    │
                                       │         │   │   │   │    │
                                  TASK-020 ──────┼───┼───┼───┼──► TASK-024
                                                 │   │   │   │
                    TASK-007 + TASK-009 + TASK-012│   │   │   │
                                       │         │   │   │   │
                                  TASK-021       │   │   │   │
                                                 │   │   │   │
                                  TASK-003       │   │   │   │
                                       │         │   │   │   │
                                  TASK-022       │   │   │   │
                                                 │   │   │   │
               TASK-008 + 012 + 013 + 014 + 015  │   │   │   │
                                       │         │   │   │   │
                                  TASK-023       │   │   │   │

CLI critical path:
  001 → 002 → 004 → 006a → 006b → 007 → 008 → 009 → 012 → 015 → 024
  (11 tasks)


MODULE TRACK (Phase 7, independent of CLI track):

TASK-025 ──► TASK-026 ──► TASK-027 ──► TASK-028
                                  │
                                  └──► TASK-029
                                          │
                           TASK-028 + TASK-029
                                          │
                                     TASK-030 ──► TASK-031 ──┬─► TASK-032
                                                             └─► TASK-033

Module critical path:
  025 → 026 → 027 → 029 → 030 → 031 → 032
  (7 tasks, plus TASK-033 as validation gate parallel to 032)

TASK-030 modifies output of: TASK-003, 004, 009, 012, 013, 014, 015
TASK-031 modifies output of: TASK-007, 008, 009, 010, 011, 012, 013, 014, 015, 016, 020
TASK-033 re-validates: all tasks modified by TASK-030 and TASK-031

Module tasks 025-029 (C code) can develop in parallel with CLI work.
TASK-030+ (dispatch integration) requires CLI track stable.
```

### 8.4 Risk-Ordered Priorities

| Risk | Task(s) | Why Front-Loaded |
|---|---|---|
| CLI output parsing fragility | TASK-003, TASK-004 | If `mtp-detect` / `mtp-files` output can't be reliably parsed, nothing works. Real fixture data validates the approach. |
| Tramp API compatibility (28.1+) | TASK-005, TASK-007 | If `tramp--with-startup` or connection patterns differ across versions, core integration breaks. CI matrix catches early. |
| Path resolution correctness | TASK-006a, TASK-006b | Object tree / path index is the foundation for every file operation. Bugs cascade everywhere. |
| Cache invalidation correctness | TASK-012 (first write) | Full re-fetch must work before building more write operations on top. |
| Multi-device CLI limitation | TASK-017 | DA-05 (CLI tools may not support device targeting) could limit multi-device. Testing early reveals the constraint. |
| Module FFI stability | TASK-025, TASK-026 | If the dynamic module crashes Emacs or fails to link, the entire Phase 7 track is blocked. Build and load testing early de-risks this. |
| Cross-backend parity | TASK-027 (cross-verify) | If module and CLI backends return different results for the same device, users get inconsistent behavior. Cross-verification tests catch this before dispatch integration. |
| MoveObject device support | TASK-029 | If the target devices don't support MoveObject, the three-tier rename falls back to copy+delete (same as CLI). Testing early sets expectations. |

---

## 9. Design Assumptions

| ID | Assumption | Rationale | Risk if Wrong |
|---|---|---|---|
| DA-01 | `mtp-files` output alone reconstructs the full directory tree (Parent ID field maps files to folders) | Research doc shows Parent ID in output format | Need to also parse `mtp-folders` and merge; adds backend function |
| DA-02 | `mtp-sendfile` names the uploaded file from local file basename | CLI args are `<local_path> <parent_id> <storage_id>` with no name param | Would need post-upload rename or wrapper |
| DA-03 | `tramp-skeleton-*` macros NOT available in Emacs 28.1; handlers implement boilerplate manually | Macros added in Emacs 29 | If available in 28.1, handlers get simpler (less code, good problem) |
| DA-04 | Typical devices have < 2,000 files; full `mtp-files` parse takes < 2 seconds | Supernote primary use case, limited storage | v1.0: 10,000+ file devices slow; bridge backend addresses. **v2.0**: module backend addresses via per-directory listing |
| DA-05 | libmtp CLI tools auto-detect single device but have no flag for targeting specific device by bus/serial | CLI docs show no device-selection flags | v1.0: Multi-device limited to "one at a time" until bridge backend. **v2.0**: module backend resolves via bus/devnum targeting; CLI remains single-device |
| DA-06 | `silex/emacs:28.2-ci` is earliest available 28.x Docker image | Docker Hub listing | May need custom image or accept 28.2 as proxy for 28.1 |
| DA-07 | `mtp-files` output may not include modification dates | Research doc sample shows no mtime field | v1.0: Dired shows placeholder time; functional but cosmetically poor. **v2.0**: module backend provides real mtime from `LIBMTP_file_t.modificationdate`; CLI unchanged |
| DA-08 | Emacs dynamic module support is available on macOS and Linux when compiled with `--with-modules` | Research doc confirms Emacs 30.2 has modules enabled | Module backend unavailable on minimal Emacs builds; CLI fallback covers this |
| DA-09 | `LIBMTP_Open_Raw_Device_Uncached` is preferred over `LIBMTP_Open_Raw_Device` for the module | Uncached mode avoids a full metadata fetch on open; we query per-directory on demand | If uncached mode has bugs or limitations on certain devices, may need to switch to cached open |
| DA-10 | `LIBMTP_Get_Files_And_Folders` with storage_id=0 searches all storages at root | libmtp API docs suggest 0 means "all" for some functions | May need to iterate storages explicitly; `mtp-module-storage-info` provides the list |

---

## 10. Design Decisions & Trade-offs

| ID | Decision | Alternatives Considered | Rationale | Reqs |
|---|---|---|---|---|
| DD-01 | CLI subprocess backend as universal fallback | CLI only, no module | v1.0: Pure Elisp, zero compilation, faster to prototype. Bridge deferred to Phase 2. **v2.0**: CLI remains universal fallback; module adds performance and capabilities on top. | NFR-003 |
| DD-02 | Full `mtp-files` re-fetch after writes (CLI backend) | Surgical cache mutation | v1.0: Re-fetch always correct; surgical risks divergence. Bridge enables per-directory refresh later. **v2.0**: CLI unchanged; module backend eliminates this entirely with per-operation queries through persistent connection. | NFR-004 |
| DD-03 | Simple function dispatch in mtp-backend.el | `cl-defgeneric` / `cl-defmethod` | v1.0: Simple function indirection; single backend in MVP. **v2.0**: Dispatch via `pcase` on `mtp-backend-type`; override via dynamic binding for testing. `cl-defgeneric` rejected as overkill for two backends. | — |
| DD-04 | Three-tier rename for module (MoveObject -> SetObjectPropValue -> copy+delete), copy+delete only for CLI | Same strategy for both backends | v1.0: Copy+delete only for CLI; backend interface designed for bridge to add tiers 1-2 later. **v2.0**: Module gets full three-tier; CLI remains copy+delete. | FR-008 |
| DD-05 | `"mtp"` method name with GVFS conditional | Always `"mtpfs"` | `/mtp::/` is intuitive syntax. Conditional avoids conflict on GVFS overlap. | FR-002 |
| DD-06 | No custom insert-directory handler | Custom Dired formatting | Default `tramp-handle-insert-directory` works via `ls-lisp` calling our attribute handlers. | FR-003 |
| DD-07 | Per-device bookmarks via known-devices registry | Flat `mtp-bookmarks` alist | Scales to multiple devices; users customize per device with sane defaults. | FR-013 |
| DD-08 | ERT with `cl-letf` mocks | Buttercup test framework | Built-in, no dependency, matches Tramp's own test approach. | NFR-009 |
| DD-09 | Init-directory isolation for all make targets | No isolation | Deterministic builds; user config never leaks into tests. Pattern proven in quake-frame.el. | NFR-009 |
| DD-10 | Named daemon integration tests | Manual-only device testing | Scripted, repeatable verification with real devices. Same daemon pattern as quake-frame.el. | NFR-010 |
| DD-11 | Emacs dynamic module over bridge process | C bridge process with JSON over stdin/stdout | Simpler architecture (no IPC protocol, no process management, no JSON parsing). Crash risk bounded by thin FFI wrapper (~300 LOC). | NFR-004 |
| DD-12 | No caching for module backend | Full-device cache like CLI, or per-directory TTL cache | Simplest correct approach. Persistent connection makes uncached per-operation queries fast. Tramp's built-in file property cache handles the UI layer. Add custom caching later only if user feedback indicates need. | NFR-004 |
| DD-13 | Multiple device handles via user-ptr | Single global device pointer | Natural multi-device support. Each open device is a separate user-ptr with its own GC finalizer. No global state beyond LIBMTP_Init(). | FR-010 |
| DD-14 | Search all storages at root level when storage-id is 0 | Require explicit storage-id | Handles SD cards transparently. Most devices have one storage; multi-storage devices work without user configuration. | FR-003 |

---

## 11. Execution Notes

### 11.1 Execution Order

Tasks MUST be executed in dependency order per Section 8.3. The CLI track and module track can proceed in parallel. The critical paths are:
- CLI: TASK-001 -> 002 -> 004 -> 006a -> 006b -> 007 -> 008 -> 009 -> 012 -> 015 -> 024 (11 tasks)
- Module: TASK-025 -> 026 -> 027 -> 029 -> 030 -> 031 -> 032 (7 tasks)

TASK-030 (dispatch refactoring) touches `mtp-backend.el` and should be done after the CLI track is stable.

### 11.2 Validation Gates

After each task, run `make all` (compile + lint + test). All three must pass before proceeding. If a task adds new source, byte-compilation must produce zero warnings. If a task adds new functions, they must have docstrings (checkdoc). If a task adds new behavior, it must have ERT tests.

For module tasks, also run `make module` after changes to `mtp-module.c` and `make check-module` to verify the module loads.

### 11.3 Fixture Data Capture

TASK-003 and TASK-004 require real CLI output from physical devices. Before starting those tasks, capture:

```sh
mtp-detect > test/fixtures/mtp-detect-supernote.txt 2>&1
mtp-files > test/fixtures/mtp-files-supernote.txt 2>&1
```

With no device connected:
```sh
mtp-detect > test/fixtures/mtp-detect-none.txt 2>&1
```

This fixture data drives all mock-based tests.

### 11.4 File Structure

```text
mtp.el/
├── mtp.el                  Public API, commands, customization, device registry
├── mtp-tramp.el            Tramp method, handlers, object tree, path resolution
├── mtp-backend.el          Backend dispatch + CLI implementation
├── mtp-module.el           Elisp loader shim for dynamic module
├── mtp-module.c            Dynamic module C source (links libmtp)
├── Makefile                compile, lint, test, test-integ, module, check-module, clean
├── COPYING                 GPL-3.0-or-later
├── .gitignore              *.elc, *.dylib, *.so
├── .forgejo/
│   └── workflows/
│       └── ci.yml          Forgejo Actions: compile/lint/test x Emacs 28/29/30 + module-compile
├── dev/
│   ├── init.el             Minimal init for --init-directory isolation
│   └── run-lint.el         package-lint runner
├── test/
│   ├── mtp-test.el         ERT test suite
│   ├── test-integ.sh       Integration test script (named daemon + real device)
│   └── fixtures/
│       ├── mtp-detect-supernote.txt
│       ├── mtp-detect-android.txt
│       ├── mtp-detect-multi.txt
│       ├── mtp-detect-none.txt
│       ├── mtp-files-supernote.txt
│       └── mtp-files-empty.txt
└── docs/
    ├── REQUIREMENTS.md
    ├── SPEC.md
    └── research/
        ├── mtp-protocol-research.md
        ├── tramp-integration-research.md
        └── package-design.md
```

### 11.5 Coding Conventions

- No comments in source code (per CLAUDE.md / NFR-011)
- `mtp-` prefix for all public symbols
- `mtp-tramp-` prefix for Tramp-layer internals
- `mtp-backend-` prefix for backend dispatch functions
- `mtp-tramp-handle-` prefix for Tramp handler functions
- `mtp-module-` prefix for dynamic module functions
- `mtp--` prefix (double dash) for private helpers
- All `defcustom` in `mtp.el` only
- All `defvar` for internal state use `mtp--` prefix
- Use `rx` for all regexp construction
- Use `pcase` or `cond` over nested `if`
- Signal `file-error` for all Tramp-visible errors
- Signal `user-error` for interactive command errors
- Use `tramp-message` (not `message`) for debug/progress output
- Module C code: no comments, `snake_case` for static functions, `mtp_module_` prefix for exported functions

### 11.6 Emacs Version Compatibility

- Minimum: 28.1 (package header declares `(emacs "28.1")`)
- Do NOT use `tramp-skeleton-*` macros (Emacs 29+)
- Test against: 28.2, 29.4, 30.2 in CI
- Use `tramp--with-startup` (available in 28.1) for deferred registration
- Use `with-parsed-tramp-file-name` (available in 28.1) for filename destructuring
- Dynamic module requires `module-file-suffix` to be non-nil (Emacs compiled with `--with-modules`)

### 11.7 Module Build Requirements

- C11 compiler (cc, gcc, or clang)
- `pkg-config` with `libmtp` package available
- `libmtp` development headers (e.g., `libmtp-dev` on Debian, included with `brew install libmtp` on macOS)
- Emacs with dynamic module support (`module-file-suffix` non-nil)

Build command: `make module`
Verify command: `make check-module`

Users without these requirements simply don't get the module — the CLI backend works identically.

---

## 12. Glossary

| Term | Definition |
|---|---|
| MTP | Media Transfer Protocol. USB protocol for file transfer between host and device. |
| libmtp | Open-source C library implementing MTP initiator. Provides CLI tools and C API. |
| Tramp | Transparent Remote Access, Multiple Protocols. Emacs remote file access framework. |
| GVFS | GNOME Virtual File System. Linux-only filesystem abstraction using D-Bus. |
| Object handle | 32-bit numeric identifier for a file/folder on MTP device, valid within session only. |
| Storage ID | 32-bit numeric identifier for a storage area (internal storage, SD card). |
| Dired | Emacs directory editor. Renders file listings, supports file management operations. |
| Handler alist | Alist mapping Emacs file operations to handler functions in a Tramp method. |
| Connection property | Per-connection cached data in Tramp (device metadata, object tree). |
| File property | Per-file cached data in Tramp (attributes, existence). |
| Known device | Entry in `mtp-known-devices` mapping serial number to user-facing name and bookmarks. |
| Dynamic module | Compiled C shared library loaded into Emacs at runtime via `module-load`. |
| user-ptr | Emacs Lisp type wrapping an opaque C pointer with optional GC finalizer. |
| Backend dispatch | The mechanism in `mtp-backend.el` that routes operations to module or CLI based on `mtp-backend-type`. |

---

## Document History

| Version | Date | Author | Changes |
|---|---|---|---|
| 1.0 | 2025-07-15 | Solution Architect (AI-Assisted) | Initial spec |
| 2.0 | 2026-02-13 | Solution Architect (AI-Assisted) | Added dynamic module backend (Phase 7), backend dispatch layer, multi-device module support, three-tier rename, observability/testability criteria, cross-backend verification |
