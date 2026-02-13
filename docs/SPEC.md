# Solution Specification: mtp.el

**Version:** 1.0
**Date:** 2025-07-15
**Author:** Solution Architect (AI-Assisted)
**Status:** Draft
**Source Requirements:** docs/REQUIREMENTS.md

---

## 1. Executive Summary

mtp.el is a three-file Emacs Lisp package that provides transparent MTP (Media Transfer Protocol) device access from Emacs via Tramp integration. It targets macOS (and Linux without GVFS) where Tramp's built-in GVFS-based MTP support is unavailable. The MVP uses libmtp CLI tools as subprocesses (`call-process`), caches the full file listing on connection open, and serves all read operations from an in-memory hash table. Write operations invalidate the cache via full re-fetch. The package follows `tramp-adb.el` patterns closely and is designed for MELPA distribution.

---

## 2. Architecture Overview

### 2.1 Architecture Style

Three-layer library with clear dependency flow. Not a client-server system — a single Emacs Lisp package with internal module boundaries.

**Justification**: The three-file split isolates CLI output parsing fragility (Constraint: "CLI output is human-readable, not structured") behind a backend abstraction, enabling a future bridge backend (Phase 2) as a drop-in replacement. Follows the separation pattern recommended in REQUIREMENTS.md Section 14.2.

### 2.2 System Component Map

```text
┌─────────────────────────────────────────────────┐
│  mtp.el                                          │
│  Public API: commands, customization, device     │
│  registry, mtp-devices-mode                      │
└──────────────────────┬──────────────────────────┘
                       │ requires
┌──────────────────────▼──────────────────────────┐
│  mtp-tramp.el                                    │
│  Tramp method registration, handler alist,       │
│  file operation handlers, object tree cache,     │
│  path-to-ID resolution, connection management    │
└──────────────────────┬──────────────────────────┘
                       │ requires
┌──────────────────────▼──────────────────────────┐
│  mtp-backend.el                                   │
│  Backend abstraction + libmtp CLI implementation  │
│  call-process wrappers, output parsing (rx),      │
│  dependency check on load                         │
└──────────────────────┬──────────────────────────┘
                       │ call-process
                  ┌────▼─────────┐
                  │ libmtp CLI   │
                  │ mtp-detect   │
                  │ mtp-files    │
                  │ mtp-getfile  │
                  │ mtp-sendfile │
                  │ mtp-delfile  │
                  │ mtp-newfolder│
                  └──────┬───────┘
                         │ libusb
                  ┌──────▼───────┐
                  │ MTP Device   │
                  │ (USB)        │
                  └──────────────┘
```

### 2.3 Communication Patterns

All communication is synchronous subprocess invocation via `call-process` / `tramp-call-process`. Each CLI invocation opens and closes the USB device. No persistent connection in the MVP.

**Mitigation for latency**: Full file listing cached on first access. All read operations (file-attributes, directory-files, file-exists-p, completions) served from cache with zero CLI calls. Only write operations (upload, delete, mkdir, rename) and the initial connection trigger CLI calls.

---

## 3. Technology Stack

| Layer | Technology | Version | Justification (Req IDs) |
|---|---|---|---|
| Language | Emacs Lisp | — | Only option for Emacs packages (NFR-011) |
| Min Emacs | 28.1 | 28.1+ | NFR-001; modern Tramp APIs, built-in cl-lib |
| Tramp | built-in | — | FR-002, INT-007; file name handler framework |
| cl-lib | built-in | — | cl-letf (testing), cl-loop, cl-defstruct |
| seq | built-in | — | Sequence operations |
| rx | built-in | — | Structured regexps for CLI parsing (INT-001–006) |
| System dep | libmtp | 1.1.22+ | NFR-003; `brew install libmtp` |
| Testing | ERT (built-in) | — | NFR-009; cl-letf for mocking |
| CI | Forgejo Actions | — | NFR-012; silex/emacs containers |
| Linting | package-lint + checkdoc | — | NFR-011; MELPA requirement |
| License | GPL-3.0-or-later | — | NFR-013 |
| Distribution | Codeberg + MELPA | — | NFR-012 |

No external Elisp dependencies. No `transient` in MVP (deferred to Phase 2).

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

Source: `mtp-detect` output (INT-001). Stored as Tramp connection property `"mtp-device"`.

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

Source: `mtp-files` output (INT-002). Cached in object tree hash tables.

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

```text
Tramp Connection Properties (per device)
├── "mtp-device"        → device plist
├── "mtp-object-tree"   → hash-table: object-id → object plist
├── "mtp-path-index"    → hash-table: absolute-path → object-id
└── "mtp-root-objects"  → list of object-ids at storage root

Tramp File Properties (per path, per device)
├── "file-attributes"   → attributes list (standard Emacs format)
├── "file-exists-p"     → t/nil
└── "directory-files"   → list of filenames
```

**Cache lifecycle:**

1. **Populate**: On first access (`mtp-tramp-maybe-open-connection`), run `mtp-detect` then `mtp-files`. Parse all objects. Build `mtp-object-tree` (hash by ID) and `mtp-path-index` (hash by resolved path). O(n) where n = total files on device.

2. **Read**: All `file-attributes`, `directory-files`, `file-exists-p`, `file-name-all-completions` served from cache. Zero CLI calls for reads after initial load.

3. **Invalidate on write**: After `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`, or rename: flush Tramp file properties for affected directories, re-run `mtp-files`, rebuild object tree and path index. Full re-fetch is always correct; surgical mutation deferred to bridge backend where per-directory listing (`LIBMTP_Get_Files_And_Folders`) makes it reliable.

4. **Manual flush**: `mtp-disconnect` flushes all connection and file properties. Dired `g` (revert) flushes file properties for that directory.

### 4.4 Path Resolution

MTP uses object handles, not paths. The Tramp localname `/Document/subfolder/file.pdf` must resolve to an object ID.

```text
resolve-path("/Document/subfolder/file.pdf"):
  1. Look up "/Document/subfolder/file.pdf" in mtp-path-index hash table
  2. Return object plist if found, nil if not
  → O(1) after initial tree build
```

The path index is built by walking all objects once, reconstructing paths by following parent-id chains from each object to the root.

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
| `mtp-known-devices` | alist (serial → plist) | `nil` | FR-010 |
| `mtp-default-bookmarks` | alist (name → path) | Supernote defaults | FR-013 |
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
  - No DEVICE, one device connected → use it
  - No DEVICE, multiple devices → completing-read prompt
  - C-u prefix → always prompt for device
  - PATH defaults to "/"
  - No devices → user-error with message
```

#### `mtp-list-devices` (FR-012)

```text
(mtp-list-devices)

Displays *MTP Devices* buffer in mtp-devices-mode.
  - Each device: model, manufacturer, serial, storage (human-readable)
  - Each entry is a text button → calls mtp-browse for that device
  - No devices → informative message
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
  - Multiple devices, no DEVICE arg → prompt
  - Already disconnected → no-op (no error)
```

### 5.4 Non-Interactive Public Functions

```text
(mtp-devices) → list of device plists
  Calls mtp-backend-detect, returns structured data.
  Reqs: FR-001

(mtp-device-connected-p &optional DEVICE) → boolean
  Checks if DEVICE (name/serial/bus string) is connected.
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
  2. Found → use stored :name
  3. Not found → auto-register:
     a. Generate name: "Supernote_A5_X" (spaces → underscores)
     b. Check uniqueness against existing :name values
     c. Conflict → append "_2", "_3", etc.
     d. Add ("ABC123" . (:name "Supernote_A5_X" :bookmarks nil))
     e. Persist via customize-save-variable
```

### 5.7 Tramp File Name Syntax

```text
/mtp:DEVICE:/path/on/device
```

DEVICE resolution order:
1. Match against `:name` in `mtp-known-devices` → get serial → match connected
2. Match against raw device model/serial/bus (unregistered devices)
3. Empty DEVICE: auto-detect single device; error if multiple

### 5.8 Tramp Method Registration

```text
Check (bound-and-true-p tramp-gvfs-enabled):
  - nil  → register as "mtp"
  - non-nil → register as "mtpfs", emit warning via display-warning

Use tramp--with-startup to defer registration.
Register: method in tramp-methods, default empty host, completion function.
Register: file name predicate + handler via tramp-register-foreign-file-name-handler.
```

### 5.9 Tramp Handler Alist

**Custom MTP handlers** (prefixed `mtp-tramp-handle-`):

| Operation | Handler | Data Source | Req |
|---|---|---|---|
| `copy-file` | `mtp-tramp-handle-copy-file` | `mtp-getfile` / `mtp-sendfile` | FR-004, FR-005 |
| `delete-directory` | `mtp-tramp-handle-delete-directory` | `mtp-delfile` (recursive) | FR-006 |
| `delete-file` | `mtp-tramp-handle-delete-file` | `mtp-delfile` | FR-006 |
| `directory-files-and-attributes` | `mtp-tramp-handle-directory-files-and-attributes` | cache | FR-003 |
| `file-attributes` | `mtp-tramp-handle-file-attributes` | cache | FR-003 |
| `file-executable-p` | `mtp-tramp-handle-file-executable-p` | always nil | — |
| `file-exists-p` | `mtp-tramp-handle-file-exists-p` | cache | FR-003 |
| `file-local-copy` | `mtp-tramp-handle-file-local-copy` | `mtp-getfile` | FR-004 |
| `file-name-all-completions` | `mtp-tramp-handle-file-name-all-completions` | cache | FR-009 |
| `file-readable-p` | `mtp-tramp-handle-file-readable-p` | same as exists-p | — |
| `file-system-info` | `mtp-tramp-handle-file-system-info` | connection property | FR-017 |
| `file-writable-p` | `mtp-tramp-handle-file-writable-p` | always t | — |
| `make-directory` | `mtp-tramp-handle-make-directory` | `mtp-newfolder` | FR-007 |
| `rename-file` | `mtp-tramp-handle-rename-file` | copy + delete | FR-008 |
| `write-region` | `mtp-tramp-handle-write-region` | `mtp-sendfile` | FR-005 |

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
- Times: all set to object modification time (MTP provides only mtime)
- MODE: synthetic Unix permission string
- INODE: object handle (unique within session)

### 5.11 Backend Abstraction

`mtp-backend.el` exposes functions wrapping CLI tools. Simple function indirection (not `cl-defgeneric`). Each function calls the corresponding CLI tool via `call-process`, parses output, and returns structured data or signals `file-error`.

```text
(mtp-backend-detect) → list of device plists
  Runs: mtp-detect
  Reqs: FR-001, INT-001

(mtp-backend-list-files DEVICE) → list of object plists
  Runs: mtp-files
  Reqs: FR-003, INT-002

(mtp-backend-get-file DEVICE OBJECT-ID LOCAL-PATH) → local-path
  Runs: mtp-getfile <object-id> <local-path>
  Reqs: FR-004, INT-003

(mtp-backend-send-file DEVICE LOCAL-PATH PARENT-ID STORAGE-ID) → t
  Runs: mtp-sendfile <local-path> <parent-id> <storage-id>
  Reqs: FR-005, INT-004

(mtp-backend-delete-file DEVICE OBJECT-ID) → t
  Runs: mtp-delfile <object-id>
  Reqs: FR-006, INT-005

(mtp-backend-make-directory DEVICE NAME PARENT-ID STORAGE-ID) → t
  Runs: mtp-newfolder <name> <parent-id> <storage-id>
  Reqs: FR-007, INT-006

(mtp-backend-rename-file DEVICE SOURCE-ID DEST-PARENT-ID
                         DEST-STORAGE-ID NEW-NAME) → t
  CLI impl: get-file to temp → send-file → delete-file source
  Reqs: FR-008
```

### 5.12 Connection Open Flow

```text
mtp-tramp-maybe-open-connection(VEC):
  1. Extract host from VEC (device identifier, may be empty)
  2. If already connected (dummy process alive): return
  3. Run mtp-backend-detect → list of devices
  4. If no devices: signal file-error
  5. Resolve host:
     - Empty host + 1 device → use it
     - Empty host + N devices → signal error listing available devices
     - Non-empty host → match against known device names, then raw properties
     - No match → signal file-error "Device not found: HOST"
  6. Auto-register unknown device in mtp-known-devices
  7. Store device plist as connection property "mtp-device"
  8. Run mtp-backend-list-files → flat object list
  9. Build object tree (hash: id → plist) and path index (hash: path → id)
  10. Store as connection properties
  11. Create dummy process via make-pipe-process for connection buffer
  12. Set uid-string = "mtp", gid-string = "mtp"
```

---

## 6. Testing & Verification

### 6.1 Verification Chain

Every commit must pass the first three tiers. Tiers 4-5 run locally before release.

| Tier | Target | What | Where | Req |
|---|---|---|---|---|
| 1 | `make compile` | Byte-compile with `byte-compile-error-on-warn` | CI | NFR-011 |
| 2 | `make lint` | `package-lint` + `checkdoc` | CI | NFR-011 |
| 3 | `make test` | ERT batch tests, `cl-letf` mocks on `call-process` | CI | NFR-009 |
| 4 | `make test-integ` | Named daemon + real device, scripted via `emacsclient -e` | Local | NFR-010 |
| 5 | Manual checklist | Multi-device, disconnect/reconnect, edge cases | Local | NFR-010 |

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
| `mtp-test-path-resolve` | Path → object-ID from cached tree, nesting, nonexistent | Object tree fixture |
| `mtp-test-device-registry` | Auto-registration, name uniqueness, lookup | `mtp-backend-detect` |
| `mtp-test-tramp-attrs` | `file-attributes` returns correct format | Cache fixture |
| `mtp-test-tramp-directory` | `directory-files-and-attributes` returns correct listing | Cache fixture |
| `mtp-test-tramp-completion` | Tab completion: device names, file paths | `mtp-backend-detect`, cache |
| `mtp-test-error-handling` | Missing tools, disconnection, session lock, multi-device | `executable-find`, `call-process` |

### 6.6 Manual Integration Checklist

| Test | Device | Pass Criteria |
|---|---|---|
| Browse root | Supernote | Dired shows top-level folders |
| Browse root | Android | Dired shows top-level folders |
| Download file | Supernote | PDF copied to local, opens in Emacs |
| Upload file | Supernote | PDF appears on device |
| Delete file | Supernote | File removed, listing updates |
| Create directory | Supernote | Folder created on device |
| Rename file | Supernote | File renamed (copy+delete) |
| Tab completion | Supernote | Device names and paths complete |
| Multi-device | Both | Each accessible via own Tramp path |
| Disconnect mid-op | Supernote | Clean error, no hang |
| Reconnect | Supernote | Works without restart |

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
```

### 7.3 Makefile

```makefile
EMACS    ?= emacs
INIT_DIR := --init-directory=$(CURDIR)/dev
BATCH    := $(EMACS) $(INIT_DIR) --batch

SRCS     := mtp.el mtp-tramp.el mtp-backend.el
TESTS    := test/mtp-test.el

.PHONY: all compile lint test test-integ clean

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

clean:
	rm -f *.elc
```

### 7.4 MELPA Recipe

```elisp
(mtp :fetcher codeberg
     :repo "USER/mtp.el"
     :files ("mtp.el" "mtp-tramp.el" "mtp-backend.el"))
```

### 7.5 Package Quality Gates

| Gate | Tool | Acceptance |
|---|---|---|
| Byte-compiles | `batch-byte-compile` | Zero warnings on 28.2, 29.4, 30.2 |
| Package lint | `package-lint` | Zero errors |
| Checkdoc | `checkdoc` | Zero warnings |
| Tests pass | ERT | All pass on 28.2, 29.4, 30.2 |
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

### 8.2 Task Breakdown

#### Phase 1: Foundation

**TASK-001: Project Scaffolding**
- Depends on: —
- Size: S
- Description: Create the repository structure with three source files (`mtp.el`, `mtp-tramp.el`, `mtp-backend.el`), `test/mtp-test.el`, `test/fixtures/` directory, `dev/init.el`, `dev/run-lint.el`, `Makefile`, `COPYING` (GPL-3.0-or-later), `.forgejo/workflows/ci.yml`. Each source file gets its package header, `require` statements, and `provide` form. `mtp.el` defines the `mtp` customization group under `files` and `tramp`, all `defcustom` variables for program names, `mtp-known-devices`, `mtp-default-bookmarks`, and `mtp-default-device`. `dev/init.el` is minimal: disable startup, add project root to `load-path`, require `mtp`. Makefile has `compile`, `lint`, `test`, `test-integ`, `clean` targets using `--init-directory=$(CURDIR)/dev`.
- Files: `mtp.el`, `mtp-tramp.el`, `mtp-backend.el`, `test/mtp-test.el`, `dev/init.el`, `dev/run-lint.el`, `Makefile`, `COPYING`, `.forgejo/workflows/ci.yml`
- Acceptance: `make compile` succeeds with zero warnings. `make lint` passes. `(require 'mtp)` loads without error in batch mode.
- Reqs: NFR-011, NFR-013

**TASK-002: Dependency Check on Load**
- Depends on: TASK-001
- Size: S
- Description: In `mtp-backend.el`, at load time, check that `mtp-detect-program` is available via `executable-find`. If not found, signal an error: `"mtp.el: required program '%s' not found. Install with: brew install libmtp"`. The `(require 'mtp)` chain must fail if the dependency check fails. Add ERT tests that mock `executable-find` to return nil and verify the error is signaled with the correct message, and that mock returning a path allows load to succeed.
- Files: `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: `(require 'mtp)` fails with actionable error when `mtp-detect` is absent. Succeeds when present. Tests pass.
- Reqs: FR-016, NFR-008

**TASK-003: Parse mtp-detect Output**
- Depends on: TASK-002
- Size: M
- Description: Implement `mtp-backend-detect` in `mtp-backend.el`. Calls `mtp-detect-program` via `call-process`, captures stdout, parses it into a list of device plists with keys `:name`, `:model`, `:manufacturer`, `:serial`, `:bus`, `:devnum`, `:storage-id`, `:storage-total`, `:storage-free`. Handle: zero devices (empty list), one device, multiple devices, and malformed output (skip unparseable entries). Use `rx` for regexp patterns. Capture real `mtp-detect` output from the Supernote as test fixture data in `test/fixtures/mtp-detect-supernote.txt`. Add ERT tests mocking `call-process` with fixture data for each case.
- Files: `mtp-backend.el`, `test/mtp-test.el`, `test/fixtures/mtp-detect-*.txt`
- Acceptance: Parses real Supernote `mtp-detect` output correctly. Returns empty list for no devices. Tests pass for all cases.
- Reqs: FR-001, INT-001

**TASK-004: Parse mtp-files Output**
- Depends on: TASK-002
- Size: M
- Description: Implement `mtp-backend-list-files` in `mtp-backend.el`. Calls `mtp-files-program` via `call-process`, parses output into a flat list of object plists with keys `:id`, `:name`, `:size`, `:type` (`file` or `dir`), `:parent-id`, `:storage-id`, `:mtime`. The `mtp-files` output has entries separated by blank lines, with fields `File ID:`, `Filename:`, `File size N (... KB) bytes`, `Parent ID:`, `Storage ID:`, `Filetype:` (where `Filetype: FOLDER` indicates directory). Note: modification date may be absent in `mtp-files` output (DA-07) — if so, use 0 as placeholder and document. Capture real output in `test/fixtures/mtp-files-supernote.txt`. Add ERT tests for: normal listing, empty device, directory entries, files with spaces, zero-byte files.
- Files: `mtp-backend.el`, `test/mtp-test.el`, `test/fixtures/mtp-files-*.txt`
- Acceptance: Parses real Supernote `mtp-files` output correctly. Object count matches expected. Tests pass.
- Reqs: FR-003, INT-002

**TASK-005: Tramp Method Registration**
- Depends on: TASK-001
- Size: M
- Description: In `mtp-tramp.el`, register the Tramp method. Check `(bound-and-true-p tramp-gvfs-enabled)`: if nil, register as `"mtp"`; if non-nil, register as `"mtpfs"` and emit a warning via `display-warning`. Use `tramp--with-startup` to defer registration. Register: method in `tramp-methods`, default empty host in `tramp-default-host-alist`, completion function via `tramp-set-completion-function`. Define `mtp-tramp-file-name-p` predicate and `mtp-tramp-file-name-handler` dispatch function. Register via `tramp-register-foreign-file-name-handler`. Define the full `mtp-tramp-file-name-handler-alist` with all ~55 operations mapped to custom handlers (stubbed as `ignore` initially), `tramp-handle-*` defaults, or `ignore` per Section 5.9. Add ERT test verifying method is registered and predicate matches `/mtp::/` paths.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: After `(require 'mtp)`, `"mtp"` appears in `tramp-methods`. `(tramp-dissect-file-name "/mtp::/")` returns a valid vector. File name predicate matches MTP paths. Tests pass.
- Reqs: FR-002

#### Phase 2: Read Operations

**TASK-006a: Build Object Tree & Path Index**
- Depends on: TASK-004
- Size: M
- Description: In `mtp-tramp.el`, implement functions to build two hash tables from the flat object list returned by `mtp-backend-list-files`. (1) `mtp-object-tree`: hash-table mapping object-id → object plist. (2) `mtp-path-index`: hash-table mapping absolute path string → object-id. Building the path index requires walking parent-id chains: for each object, follow parent-id up to root (parent-id = 0), accumulate path components, join as `"/Component/Subcomponent/filename"`. Root objects (parent-id = 0) map to `"/<name>"`. Handle multiple storage areas (different storage-ids). Return both hash tables. Add ERT tests with a fixture object list representing a realistic directory tree (root with 3 folders, subfolders, files at various depths). Verify all paths resolve correctly, including root level.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Given a flat object list, both hash tables are correctly populated. Every object is reachable by its path. Parent-chain walking handles 10+ levels. Tests pass.
- Reqs: FR-003

**TASK-006b: Path Lookup API**
- Depends on: TASK-006a
- Size: S
- Description: In `mtp-tramp.el`, implement lookup functions that downstream handlers use. `mtp-tramp-resolve-path` (path string → object plist or nil, using `mtp-path-index`). `mtp-tramp-children` (directory path → list of child object plists, by finding all objects whose parent-id matches the directory's object-id). `mtp-tramp-object-id` (path → integer object-id or nil, convenience wrapper). Add ERT tests: resolve existing file, resolve directory, resolve nonexistent path returns nil, children of root, children of subdirectory, children of empty directory.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: All lookup functions return correct results from the hash tables built in TASK-006a. Tests pass.
- Reqs: FR-003, FR-009

**TASK-007: Connection Open**
- Depends on: TASK-003, TASK-005, TASK-006a
- Size: L
- Description: Implement `mtp-tramp-maybe-open-connection` in `mtp-tramp.el` following the flow in Section 5.12. This is the most complex function in the package — it bridges Tramp's connection lifecycle expectations with MTP's connectionless CLI model. Key steps: (1) check if already connected (dummy process alive), return early if so; (2) call `mtp-backend-detect`; (3) resolve host from Tramp filename vector — empty host with one device = auto-detect, empty with multiple = error listing devices, named host = match against known devices then raw properties; (4) auto-register unknown device in `mtp-known-devices` (delegate to `mtp-device-register` in `mtp.el`); (5) call `mtp-backend-list-files` and build object tree/path index via TASK-006a functions; (6) store device plist and hash tables as connection properties; (7) create dummy process via `make-pipe-process` for the Tramp connection buffer; (8) set `"uid-string"` and `"gid-string"` connection properties to `"mtp"`. Signal `file-error` if no devices or host doesn't match. Handle `non-essential` binding (completion contexts should not trigger full connection). Add ERT tests mocking backend functions for: single device auto-detect, no devices error, host resolution by name.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Accessing `/mtp::/` with one device connected populates connection properties and cache. No device = error. Named host resolves correctly. Dummy process is alive. Tests pass.
- Reqs: FR-001, FR-002, FR-010

**TASK-008: File Attribute & Directory Handlers**
- Depends on: TASK-006b, TASK-007
- Size: M
- Description: Implement all cache-reading Tramp handlers in `mtp-tramp.el`. `mtp-tramp-handle-file-attributes`: calls `mtp-tramp-maybe-open-connection`, looks up localname in path index, returns 11-element list per Section 5.10. `mtp-tramp-handle-file-exists-p`: path index lookup, returns t/nil. `mtp-tramp-handle-directory-files-and-attributes`: calls `mtp-tramp-children` for the directory, returns `((NAME . ATTRS) ...)` list, includes `.` and `..`, respects MATCH regexp and NOSORT. `mtp-tramp-handle-file-readable-p`: delegates to exists-p. `mtp-tramp-handle-file-writable-p`: always t. `mtp-tramp-handle-file-executable-p`: always nil. Wire all into the handler alist (replace stubs from TASK-005). Note: `insert-directory` uses default `tramp-handle-insert-directory` (delegates to `ls-lisp`) — no custom handler needed. Add ERT tests for each handler with fixture cache data.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: `(file-exists-p "/mtp::/Document/")` returns t with mocked backend. `(file-attributes "/mtp::/file.pdf")` returns correctly shaped list. `(directory-files-and-attributes "/mtp::/")` returns all root entries. Opening `/mtp::/` in Dired renders via default insert-directory. Tests pass.
- Reqs: FR-003

**TASK-009: File Download (file-local-copy)**
- Depends on: TASK-007
- Size: M
- Description: Implement `mtp-backend-get-file` in `mtp-backend.el` and `mtp-tramp-handle-file-local-copy` in `mtp-tramp.el`. Backend: calls `mtp-getfile-program` via `call-process` with args `(object-id local-path)`. On non-zero exit, signal `file-error` with stderr contents. On success, return local path. Tramp handler: calls `mtp-tramp-maybe-open-connection`, resolves path to object ID via `mtp-tramp-object-id`, creates temp file via `tramp-make-tramp-temp-file`, calls `mtp-backend-get-file`, returns local temp path. Use `tramp-message` for progress reporting. This enables `insert-file-contents` (via default handler calling `file-local-copy`) and thus opening device files in Emacs buffers. Add ERT tests mocking `call-process` for success and failure.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: `(find-file "/mtp::/Document/test.pdf")` downloads to temp and opens (mocked backend). Error on nonexistent file. Tests pass.
- Reqs: FR-004, INT-003

**TASK-010: Tab Completion**
- Depends on: TASK-003, TASK-007, TASK-008
- Size: M
- Description: Implement device name completion and path completion. Device names: `mtp-tramp-parse-device-names` calls `mtp-backend-detect`, returns `((nil "Supernote_A5_X") (nil "Pixel_7") ...)` format for `tramp-set-completion-function`. Names come from known-devices registry (`:name`) for registered devices, or generated model names for unregistered ones. Path completion: `mtp-tramp-handle-file-name-all-completions` returns matching filenames from cached directory listing. Append `/` to directory names. Handle empty directory. Add ERT tests: TAB after `/mtp:` returns device names, TAB after `/mtp:device:/` returns root contents, TAB after `/mtp:device:/Document/` returns subdirectory contents.
- Files: `mtp-tramp.el`, `mtp.el`, `test/mtp-test.el`
- Acceptance: Device name completion works. Path completion works at all directory levels. Tests pass.
- Reqs: FR-009

**TASK-011: File System Info**
- Depends on: TASK-007
- Size: S
- Description: Implement `mtp-tramp-handle-file-system-info` in `mtp-tramp.el`. Returns `(TOTAL FREE AVAIL)` from the device plist stored as connection property (`:storage-total`, `:storage-free`). AVAIL = FREE.
- Files: `mtp-tramp.el`
- Acceptance: Dired mode line shows storage info for MTP directories.
- Reqs: FR-017

#### Phase 3: Write Operations

**TASK-012: File Upload (write-region & copy-file to device)**
- Depends on: TASK-009
- Size: M
- Description: Implement `mtp-backend-send-file` in `mtp-backend.el` and `mtp-tramp-handle-write-region` in `mtp-tramp.el`. Backend: calls `mtp-sendfile-program` with args `(local-path parent-id storage-id)` via `call-process`. Signal `file-error` on non-zero exit. Tramp handler: write region to temp file, resolve destination parent directory to object ID and storage ID, call `mtp-backend-send-file`, then invalidate cache: flush Tramp file properties for parent directory, re-run `mtp-backend-list-files`, rebuild object tree and path index. Also wire `mtp-tramp-handle-copy-file` for the local-to-device direction (call `mtp-backend-send-file` directly when source is local and dest is MTP). Add ERT tests for upload success and failure.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: `(write-region ... "/mtp::/Document/new.txt")` calls sendfile with correct args. `(copy-file "local.pdf" "/mtp::/Document/")` works. Cache is rebuilt after write. Tests pass.
- Reqs: FR-005, INT-004

**TASK-013: File Deletion**
- Depends on: TASK-007
- Size: M
- Description: Implement `mtp-backend-delete-file` in `mtp-backend.el` and `mtp-tramp-handle-delete-file` / `mtp-tramp-handle-delete-directory` in `mtp-tramp.el`. Backend: calls `mtp-delfile-program` with object ID. Tramp `delete-file` handler: resolve path to ID, call backend delete, invalidate cache (full re-fetch + rebuild). Tramp `delete-directory` handler: if RECURSIVE flag, collect all descendant objects depth-first from the object tree, delete each via backend, then delete the directory itself. Signal `file-error` if object doesn't exist. Add ERT tests for: single file, empty dir, recursive dir, nonexistent object.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Dired `D` on a file deletes it. Recursive directory deletion works. Error on nonexistent. Tests pass.
- Reqs: FR-006, INT-005

**TASK-014: Directory Creation**
- Depends on: TASK-007
- Size: S
- Description: Implement `mtp-backend-make-directory` in `mtp-backend.el` and `mtp-tramp-handle-make-directory` in `mtp-tramp.el`. Backend: calls `mtp-newfolder-program` with args `(name parent-id storage-id)`. Tramp handler: resolve parent path to object ID and storage ID, call backend, invalidate cache. With PARENTS flag: walk path components, creating each missing intermediate directory. Signal `file-error` if parent doesn't exist (without PARENTS) or name already exists. Add ERT tests.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Dired `+` creates a directory on device. Nested creation with PARENTS works. Tests pass.
- Reqs: FR-007, INT-006

**TASK-015: File Rename/Move**
- Depends on: TASK-012, TASK-013
- Size: M
- Description: Implement `mtp-backend-rename-file` in `mtp-backend.el` and `mtp-tramp-handle-rename-file` in `mtp-tramp.el`. Backend (CLI implementation): download source via `mtp-backend-get-file` to temp, upload to destination parent via `mtp-backend-send-file`, delete source via `mtp-backend-delete-file`, clean up temp file. The backend interface (`mtp-backend-rename-file DEVICE SOURCE-ID DEST-PARENT-ID DEST-STORAGE-ID NEW-NAME`) is designed for the future bridge backend to implement MoveObject or SetObjectPropValue without changing the Tramp handler. Tramp handler: resolve source and destination paths, call backend rename, invalidate cache. Handle cross-device rename (MTP-to-local or local-to-MTP) by delegating to copy+delete at the Tramp level. Add ERT tests for: same-dir rename, cross-dir move, cross-device.
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Dired `R` renames a file. Moving between directories works. Tests pass.
- Reqs: FR-008

**TASK-016: copy-file (All Directions)**
- Depends on: TASK-009, TASK-012
- Size: S
- Description: Complete `mtp-tramp-handle-copy-file` to handle all direction combinations. Device-to-local: call `mtp-backend-get-file` with destination path. Local-to-device: handled by TASK-012. Device-to-device (same or different device): download to temp, upload to destination. Respect KEEP-DATE argument by setting local file mtime after download. Signal `file-already-exists` if destination exists and OK-IF-ALREADY-EXISTS is nil.
- Files: `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: All copy directions work. Already-exists error fires correctly. Tests pass.
- Reqs: FR-004, FR-005

#### Phase 4: Device Management

**TASK-017: Known Devices Registry**
- Depends on: TASK-003, TASK-007
- Size: M
- Description: Implement the known-devices auto-registration in `mtp.el`. Provide `mtp-device-register` (called from `mtp-tramp-maybe-open-connection`): when `mtp-backend-detect` returns a device whose serial is not in `mtp-known-devices`, generate a name from the model (spaces → underscores), ensure uniqueness by appending `_2`, `_3` etc., add entry, persist via `customize-save-variable`. Provide `mtp-device-name` (serial → user-facing name). Provide `mtp-resolve-device-name` (user-facing name → serial). Wire into `mtp-tramp-maybe-open-connection` host resolution: match host first against known device names, then against raw device properties. Add ERT tests for: auto-registration, name uniqueness, name lookup, host resolution.
- Files: `mtp.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: First connection to a new device adds it to `mtp-known-devices`. User-assigned names resolve correctly in Tramp paths. Name collisions get numeric suffixes. Tests pass.
- Reqs: FR-010

**TASK-018: mtp-browse and mtp-jump Commands**
- Depends on: TASK-008, TASK-017
- Size: S
- Description: Implement `mtp-browse` and `mtp-jump` in `mtp.el` as `interactive` commands. Both share device resolution logic: (1) call `mtp-backend-detect`, (2) if one device use it, if multiple prompt via `completing-read` over known device names, (3) `C-u` prefix always prompts, (4) no devices signals `user-error`. `mtp-browse` opens Dired at `/mtp:NAME:/PATH` (PATH defaults to `"/"`). `mtp-jump` resolves per-device bookmarks (from `mtp-known-devices` `:bookmarks`, falling back to `mtp-default-bookmarks`), presents via `completing-read`, then opens Dired at the selected path. Extract shared device-selection logic into a private helper. Add autoload cookies.
- Files: `mtp.el`
- Acceptance: `M-x mtp-browse` opens Dired for single device. Prompts with multiple. Error with none. `M-x mtp-jump` shows bookmarks, opens selected path. Per-device bookmarks override defaults.
- Reqs: FR-011, FR-013

**TASK-019: mtp-list-devices Command**
- Depends on: TASK-003, TASK-017
- Size: M
- Description: Implement `mtp-list-devices` in `mtp.el`. Create or reuse `*MTP Devices*` buffer. Define `mtp-devices-mode` deriving from `special-mode` with keymap: `RET` → `mtp-devices-browse` (read device from button at point, call `mtp-browse`), `g` → `mtp-devices-refresh` (re-detect, repopulate buffer), `d` → `mtp-devices-disconnect`. Populate buffer with device entries: model, manufacturer, serial, storage as human-readable string (e.g. "5.2 GB / 32.0 GB"), bus location. Use `insert-text-button` for each entry with device plist as button data. When no devices: insert informative message. Add autoload cookie.
- Files: `mtp.el`
- Acceptance: `M-x mtp-list-devices` shows formatted buffer. RET opens Dired. `g` refreshes. Informative message with no devices.
- Reqs: FR-012

**TASK-020: mtp-disconnect Command**
- Depends on: TASK-007
- Size: S
- Description: Implement `mtp-disconnect` in `mtp.el`. Flush all Tramp connection properties for the device via `tramp-flush-connection-properties`. Flush file properties via `tramp-flush-directory-properties` for the device root. Kill the dummy connection process. If DEVICE not specified and multiple connected, prompt via `completing-read`. Already disconnected = no-op. Add autoload cookie.
- Files: `mtp.el`
- Acceptance: After disconnect, next access re-detects device and re-fetches file listing. No error on double-disconnect.
- Reqs: FR-014

#### Phase 5: Error Handling & Polish

**TASK-021: Device Disconnection Handling**
- Depends on: TASK-007, TASK-009, TASK-012
- Size: M
- Description: Harden all backend functions in `mtp-backend.el` for device disconnection. When `call-process` returns non-zero and stderr contains device-not-found or USB error indicators: signal `file-error` with message `"MTP device disconnected: DEVICE-NAME"`. After signaling, flush connection properties so subsequent access attempts reconnection. Wrap CLI calls with `with-timeout` to prevent indefinite blocking on stalled USB bus. Add ERT tests simulating disconnection (mock `call-process` returning error with device-error stderr).
- Files: `mtp-backend.el`, `mtp-tramp.el`, `test/mtp-test.el`
- Acceptance: Simulated disconnection produces clean error. No hang. Reconnection works. Tests pass.
- Reqs: FR-015, NFR-006

**TASK-022: MTP Session Lock Detection**
- Depends on: TASK-003
- Size: S
- Description: When `mtp-backend-detect` or any CLI tool signals the device is locked (stderr contains "LIBMTP PANIC", "PTP_ERROR_IO", or similar), signal `file-error` with message: `"MTP device is in use by another application. Close OpenMTP or Android File Transfer and try again."` Add ERT test with fixture stderr output.
- Files: `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: Clear, actionable error when another app holds MTP session. Tests pass.
- Reqs: NFR-007, NFR-008

**TASK-023: Edge Case Hardening**
- Depends on: TASK-008, TASK-012, TASK-013, TASK-014, TASK-015
- Size: M
- Description: Review and harden edge cases. (1) Files with special characters (spaces, unicode, quotes) — proper quoting in CLI args. (2) Zero-byte files — download/upload handles them. (3) Empty directories — listing returns `.` and `..` only. (4) Deep nesting — path resolution handles 10+ levels. (5) Storage full on upload — parse stderr, signal with actionable message. (6) Very long filenames. Add ERT tests for each.
- Files: `mtp-tramp.el`, `mtp-backend.el`, `test/mtp-test.el`
- Acceptance: All edge case tests pass.
- Reqs: NFR-008

#### Phase 6: Distribution

**TASK-024: Package Lint, Checkdoc & CI Finalization**
- Depends on: TASK-020
- Size: S
- Description: Finalize all three source files with correct package headers. `mtp.el` is the main file with full header: `Package-Requires: ((emacs "28.1"))`, version, author, URL (Codeberg), keywords `(comm files hardware)`, commentary section, autoload cookies on all four interactive commands and `mtp-devices`. `mtp-tramp.el` and `mtp-backend.el` get minimal headers. Finalize `.forgejo/workflows/ci.yml` and `Makefile`. Finalize `dev/run-lint.el` (package-lint runner, no shorthand handling needed). Verify `make compile`, `make lint`, `make test` all pass. Verify CI runs green on Codeberg across Emacs 28.2, 29.4, 30.2.
- Files: `mtp.el`, `mtp-tramp.el`, `mtp-backend.el`, `.forgejo/workflows/ci.yml`, `Makefile`, `dev/run-lint.el`
- Acceptance: All CI jobs pass on all three Emacs versions. `package-lint` and `checkdoc` report zero issues. `package-install-file` installs cleanly.
- Reqs: NFR-009, NFR-011, NFR-012

### 8.3 Dependency Graph

```text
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

Critical path:
  001 → 002 → 004 → 006a → 006b → 007 → 008 → 009 → 012 → 015 → 024
  (11 tasks)
```

### 8.4 Risk-Ordered Priorities

| Risk | Task(s) | Why Front-Loaded |
|---|---|---|
| CLI output parsing fragility | TASK-003, TASK-004 | If `mtp-detect` / `mtp-files` output can't be reliably parsed, nothing works. Real fixture data validates the approach. |
| Tramp API compatibility (28.1+) | TASK-005, TASK-007 | If `tramp--with-startup` or connection patterns differ across versions, core integration breaks. CI matrix catches early. |
| Path resolution correctness | TASK-006a, TASK-006b | Object tree / path index is the foundation for every file operation. Bugs cascade everywhere. |
| Cache invalidation correctness | TASK-012 (first write) | Full re-fetch must work before building more write operations on top. |
| Multi-device CLI limitation | TASK-017 | DA-05 (CLI tools may not support device targeting) could limit multi-device. Testing early reveals the constraint. |

---

## 9. Design Assumptions

| ID | Assumption | Rationale | Risk if Wrong |
|---|---|---|---|
| DA-01 | `mtp-files` output alone reconstructs the full directory tree (Parent ID field maps files to folders) | Research doc shows Parent ID in output format | Need to also parse `mtp-folders` and merge; adds backend function |
| DA-02 | `mtp-sendfile` names the uploaded file from local file basename | CLI args are `<local_path> <parent_id> <storage_id>` with no name param | Would need post-upload rename or wrapper |
| DA-03 | `tramp-skeleton-*` macros NOT available in Emacs 28.1; handlers implement boilerplate manually | Macros added in Emacs 29 | If available in 28.1, handlers get simpler (less code, good problem) |
| DA-04 | Typical devices have < 2,000 files; full `mtp-files` parse takes < 2 seconds | Supernote primary use case, limited storage | 10,000+ file devices slow; bridge backend addresses |
| DA-05 | libmtp CLI tools auto-detect single device but have no flag for targeting specific device by bus/serial | CLI docs show no device-selection flags | Multi-device limited to "one at a time" until bridge backend |
| DA-06 | `silex/emacs:28.2-ci` is earliest available 28.x Docker image | Docker Hub listing | May need custom image or accept 28.2 as proxy for 28.1 |
| DA-07 | `mtp-files` output may not include modification dates | Research doc sample shows no mtime field | Dired shows placeholder time; functional but cosmetically poor |

---

## 10. Design Decisions & Trade-offs

| ID | Decision | Alternatives Considered | Rationale | Reqs |
|---|---|---|---|---|
| DD-01 | CLI subprocess backend for MVP | C bridge process (persistent connection, JSON) | Pure Elisp, zero compilation, faster to prototype. Bridge deferred to Phase 2. | NFR-003 |
| DD-02 | Full `mtp-files` re-fetch after writes | Surgical cache mutation | Re-fetch always correct; surgical risks divergence. Bridge enables per-directory refresh later. | NFR-004 |
| DD-03 | Simple function indirection for backend | `cl-defgeneric` / `cl-defmethod` | Simpler to reason about; single backend in MVP. | — |
| DD-04 | Copy+delete only for rename | Three-tier (MoveObject → SetObjectPropValue → copy+delete) | CLI doesn't expose MoveObject. Backend interface designed for bridge to add tiers 1-2 later. | FR-008 |
| DD-05 | `"mtp"` method name with GVFS conditional | Always `"mtpfs"` | `/mtp::/` is intuitive syntax. Conditional avoids conflict on GVFS overlap. | FR-002 |
| DD-06 | No custom insert-directory handler | Custom Dired formatting | Default `tramp-handle-insert-directory` works via `ls-lisp` calling our attribute handlers. | FR-003 |
| DD-07 | Per-device bookmarks via known-devices registry | Flat `mtp-bookmarks` alist | Scales to multiple devices; users customize per device with sane defaults. | FR-013 |
| DD-08 | ERT with `cl-letf` mocks | Buttercup test framework | Built-in, no dependency, matches Tramp's own test approach. | NFR-009 |
| DD-09 | Init-directory isolation for all make targets | No isolation | Deterministic builds; user config never leaks into tests. Pattern proven in quake-frame.el. | NFR-009 |
| DD-10 | Named daemon integration tests | Manual-only device testing | Scripted, repeatable verification with real devices. Same daemon pattern as quake-frame.el. | NFR-010 |

---

## 11. Execution Notes

### 11.1 Execution Order

Tasks MUST be executed in dependency order per Section 8.3. Each task's "Depends on" field defines hard prerequisites. The critical path is: TASK-001 → 002 → 004 → 006a → 006b → 007 → 008 → 009 → 012 → 015 → 024.

### 11.2 Validation Gates

After each task, run `make all` (compile + lint + test). All three must pass before proceeding. If a task adds new source, byte-compilation must produce zero warnings. If a task adds new functions, they must have docstrings (checkdoc). If a task adds new behavior, it must have ERT tests.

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
├── mtp-backend.el          Backend abstraction + libmtp CLI implementation
├── Makefile                compile, lint, test, test-integ, clean
├── COPYING                 GPL-3.0-or-later
├── .forgejo/
│   └── workflows/
│       └── ci.yml          Forgejo Actions: compile/lint/test × Emacs 28/29/30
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
- `mtp-backend-` prefix for backend functions
- `mtp-tramp-handle-` prefix for Tramp handler functions
- `mtp--` prefix (double dash) for private helpers
- All `defcustom` in `mtp.el` only
- All `defvar` for internal state use `mtp--` prefix
- Use `rx` for all regexp construction
- Use `pcase` or `cond` over nested `if`
- Signal `file-error` for all Tramp-visible errors
- Signal `user-error` for interactive command errors
- Use `tramp-message` (not `message`) for debug/progress output

### 11.6 Emacs Version Compatibility

- Minimum: 28.1 (package header declares `(emacs "28.1")`)
- Do NOT use `tramp-skeleton-*` macros (Emacs 29+)
- Do NOT use `transient` in MVP (defer to Phase 2)
- Test against: 28.2, 29.4, 30.2 in CI
- Use `tramp--with-startup` (available in 28.1) for deferred registration
- Use `with-parsed-tramp-file-name` (available in 28.1) for filename destructuring

---

## 12. Glossary

| Term | Definition |
|---|---|
| MTP | Media Transfer Protocol. USB protocol for file transfer between host and device. |
| libmtp | Open-source C library implementing MTP initiator. Provides CLI tools. |
| Tramp | Transparent Remote Access, Multiple Protocols. Emacs remote file access framework. |
| GVFS | GNOME Virtual File System. Linux-only filesystem abstraction using D-Bus. |
| Object handle | 32-bit numeric identifier for a file/folder on MTP device, valid within session only. |
| Storage ID | 32-bit numeric identifier for a storage area (internal storage, SD card). |
| Dired | Emacs directory editor. Renders file listings, supports file management operations. |
| Handler alist | Alist mapping Emacs file operations to handler functions in a Tramp method. |
| Connection property | Per-connection cached data in Tramp (device metadata, object tree). |
| File property | Per-file cached data in Tramp (attributes, existence). |
| Known device | Entry in `mtp-known-devices` mapping serial number to user-facing name and bookmarks. |

---

## Document History

| Version | Date | Author | Changes |
|---|---|---|---|
| 1.0 | 2025-07-15 | Solution Architect (AI-Assisted) | Initial spec |
