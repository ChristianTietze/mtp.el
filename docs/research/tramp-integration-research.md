# Tramp Integration Research for MTP

## 1. Tramp Architecture Overview

### Core Concepts

Tramp (Transparent Remote Access, Multiple Protocols) intercepts Emacs file operations via `file-name-handler-alist`. When Emacs encounters a filename matching Tramp's pattern (e.g., `/method:host:/path`), it routes the operation through Tramp's handler chain.

**Key data structures:**

- **`tramp-methods`** — Alist of `(METHOD-NAME PARAM1 PARAM2 ...)` entries. Each method defines program names, arguments, and connection parameters.
- **`tramp-foreign-file-name-handler-alist`** — Alist of `(PREDICATE-FUNC . HANDLER-FUNC)` pairs. The predicate receives a dissected filename vector and returns non-nil if the handler should be used.
- **`tramp-file-name` struct** — A cl-defstruct with slots: method, user, domain, host, port, localname, hop.
- **Connection properties** — Cached per-connection data stored via `tramp-set-connection-property`/`tramp-get-connection-property`.
- **File properties** — Cached per-file data stored via `tramp-set-file-property`/`tramp-get-file-property`.

### Handler Dispatch Flow

1. Emacs calls a file operation (e.g., `file-exists-p`) on a Tramp path
2. `tramp-file-name-handler` is invoked (registered in `file-name-handler-alist`)
3. It parses the filename into a `tramp-file-name` vector via `with-parsed-tramp-file-name`
4. `tramp-find-foreign-file-name-handler` iterates `tramp-foreign-file-name-handler-alist`, calling each predicate with the vector
5. The first matching handler function is called with the operation and args
6. The handler looks up the operation in its own `*-file-name-handler-alist` and dispatches to the specific implementation

### Source File Locations (Emacs 30.2 via Homebrew)

All at `/opt/homebrew/Cellar/emacs-plus@30/30.2/share/emacs/30.2/lisp/net/`:

| File | Purpose |
|------|---------|
| `tramp.el` | Core: methods registry, file name parsing, handler dispatch, connection management |
| `tramp-sh.el` | SSH/SCP/RSH-based methods |
| `tramp-smb.el` | SMB/Samba protocol |
| `tramp-adb.el` | Android Debug Bridge — **closest analog to our MTP work** |
| `tramp-fuse.el` | FUSE mount helpers (used by sshfs, rclone) |
| `tramp-sshfs.el` | SSHFS via FUSE mount |
| `tramp-rclone.el` | rclone cloud storage via FUSE mount |
| `tramp-gvfs.el` | GVFS/D-Bus methods including **existing MTP support** |
| `tramp-container.el` | Docker/Podman/Kubernetes |

## 2. Existing MTP Support in Tramp (via GVFS)

**Critical finding:** Tramp already has MTP support via `tramp-gvfs.el`, using GVFS and D-Bus. The method name is `"mtp"`.

How it works:
- GVFS runs as a session daemon on Linux desktops with GNOME
- `tramp-gvfs.el` communicates with GVFS via D-Bus (`dbus-call-method`)
- MTP devices are discovered via `org.gtk.vfs.MTPVolumeMonitor` D-Bus service
- File operations use GVFS's mounted filesystem (typically under `~/.gvfs`)
- The `tramp-media-methods` variable lists `("afc" "gphoto2" "mtp")` as methods covered by the "mtp" Tramp method

**Why we need our own implementation:**
- GVFS requires a running GNOME session with D-Bus — not available on macOS
- The `tramp-gvfs-enabled` check requires `(featurep 'dbusbind)` and running gvfsd-fuse
- macOS uses a different stack entirely; we need `libmtp` or `go-mtpfs`/`jmtpfs` via FUSE

**Implication for method name:** Since `"mtp"` is already taken by `tramp-gvfs.el`, we must either:
1. Use a different method name (e.g., `"mtpfs"` or `"mtp-direct"`)
2. Override the GVFS handler by registering our handler first (risky)
3. Use `"mtp"` but only register when GVFS is not enabled (recommended — check `tramp-gvfs-enabled`)

## 3. How tramp-adb.el Works (Our Primary Reference)

### Method Registration

```elisp
(defconst tramp-adb-method "adb"
  "When this method name is used, forward all calls to Android Debug Bridge.")

(tramp--with-startup
 (add-to-list 'tramp-methods
              `(,tramp-adb-method
                (tramp-login-program ,tramp-adb-program)
                (tramp-login-args    (("-s" "%d") ("shell")))
                (tramp-direct-async  t)
                (tramp-tmpdir        "/data/local/tmp")
                (tramp-default-port  5555)))

 (add-to-list 'tramp-default-host-alist `(,tramp-adb-method nil ""))

 (tramp-set-completion-function
  tramp-adb-method '((tramp-adb-parse-device-names ""))))
```

Key points:
- `tramp--with-startup` defers execution until tramp.el finishes loading
- `tramp-login-program` and `tramp-login-args` define how to connect
- `tramp-default-host-alist` with `nil ""` means empty host is default (auto-detect single device)
- `tramp-set-completion-function` provides tab-completion for device names

### File Name Predicate

```elisp
(defsubst tramp-adb-file-name-p (vec-or-filename)
  "Check if it's a VEC-OR-FILENAME for ADB."
  (and-let* ((vec (tramp-ensure-dissected-file-name vec-or-filename))
             ((string= (tramp-file-name-method vec) tramp-adb-method)))))
```

### Handler Function

```elisp
(defun tramp-adb-file-name-handler (operation &rest args)
  "Invoke the ADB handler for OPERATION."
  (if-let* ((fn (assoc operation tramp-adb-file-name-handler-alist)))
      (prog1 (save-match-data (apply (cdr fn) args))
        (setq tramp-debug-message-fnh-function (cdr fn)))
    (prog1 (tramp-run-real-handler operation args)
      (setq tramp-debug-message-fnh-function operation))))
```

### Foreign Handler Registration

```elisp
(tramp--with-startup
 (tramp-register-foreign-file-name-handler
  #'tramp-adb-file-name-p #'tramp-adb-file-name-handler))
```

### File Operations Handler Alist

The `tramp-adb-file-name-handler-alist` maps ~60 file operations to handler functions. There are three categories:

1. **`tramp-handle-*`** — Default Tramp implementations that work for most methods
2. **`tramp-adb-handle-*`** — ADB-specific implementations (about 20 custom handlers)
3. **`ignore`** — Operations not supported

**ADB-specific handlers (ones that need custom implementation):**
- `copy-file` — Uses `adb pull`/`adb push`
- `delete-directory`, `delete-file` — Uses `rm`/`rmdir` via adb shell
- `directory-files-and-attributes` — Parses `ls -l` output
- `file-attributes` — Parses `ls -d -l` output
- `file-executable-p`, `file-exists-p`, `file-readable-p`, `file-writable-p` — Uses `test` commands
- `file-local-copy` — Uses `adb pull` to copy to local temp file
- `file-name-all-completions` — Parses `ls -a` output
- `file-system-info` — Parses `df -k` output
- `make-directory` — Uses `mkdir` via adb shell
- `process-file`, `make-process` — Command execution on device
- `rename-file` — Uses `mv` or copy+delete
- `set-file-modes`, `set-file-times` — Uses `chmod`/`touch`
- `write-region` — Uses `adb push`

### Device Discovery

```elisp
(defun tramp-adb-parse-device-names (_ignore)
  "Return a list of (nil host) tuples allowed to access."
  (tramp-compat-seq-keep
   (lambda (line)
     (when (string-match
            (rx bol (group (+ (not blank))) (+ blank) "device" eol) line)
       `(nil ,(tramp-compat-string-replace
               ":" tramp-prefix-port-format (match-string 1 line)))))
   (tramp-process-lines nil tramp-adb-program "devices")))
```

### Connection Opening

`tramp-adb-maybe-open-connection` establishes a persistent shell session:
1. Creates a process via `start-process` running `adb -s DEVICE shell`
2. Waits for the initial prompt
3. Sets a custom PS1 prompt for reliable output parsing
4. Disables line editing
5. Checks system properties to detect device changes
6. Optionally switches user via `su`

### Key Pattern: Command Execution via Shell

ADB maintains a persistent shell connection. Commands are sent via `tramp-adb-send-command`, which writes to the process buffer and waits for the prompt. Exit status is checked by appending `; echo tramp_exit_status $?`.

## 4. FUSE-Based Approach (tramp-sshfs.el / tramp-rclone.el)

### How FUSE Methods Work

Instead of implementing every file operation, FUSE methods:
1. Mount the remote filesystem locally using a FUSE program
2. Translate Tramp paths to local mount paths via `tramp-fuse-local-file-name`
3. Delegate most operations to standard local file functions

**Helpers from tramp-fuse.el:**
- `tramp-fuse-mount-point` — Returns the local mount directory
- `tramp-fuse-mounted-p` — Checks if already mounted
- `tramp-fuse-local-file-name` — Translates remote path to local mount path
- `tramp-fuse-unmount` — Unmounts via fusermount

### tramp-sshfs.el Pattern

```elisp
(defun tramp-sshfs-maybe-open-connection (vec)
  ;; Create dummy network process for the connection buffer
  ;; Create mount directory
  ;; Call sshfs to mount: sshfs user@host:/ /tmp/tramp.sshfs.user@host
  ;; Mark as connected
  ;; Set uid/gid properties
  )
```

Most file operations delegate to `tramp-fuse-handle-*` or `tramp-handle-*` (which in turn call local filesystem functions on the mount point). Only a few need custom handling.

### tramp-rclone.el Pattern

Similar to sshfs but uses `rclone mount`. Also provides direct `rclone copyto`/`rclone moveto` for cross-remote operations.

### FUSE Programs for MTP on macOS

| Program | Platform | Notes |
|---------|----------|-------|
| `go-mtpfs` | macOS/Linux | Go-based, available via Homebrew (`brew install go-mtpfs`) |
| `jmtpfs` | Linux primarily | Java-based, not readily available on macOS |
| `simple-mtpfs` | Linux | Not available on macOS |
| `android-file-transfer` | macOS | Provides both GUI and CLI, includes `aft-mtp-mount` FUSE binary |

## 5. Recommended Approach: Direct via libmtp CLI

### Why Not FUSE

- FUSE on macOS requires macFUSE (third-party kernel extension, notarization issues)
- Additional dependency that many users won't have
- Mount/unmount lifecycle adds complexity
- Performance overhead of maintaining a mount

### Why Direct (ADB-like) Approach

Using `mtp-tools` CLI commands (from `libmtp`, available via `brew install libmtp`):

| Command | Purpose |
|---------|---------|
| `mtp-detect` | Detect connected MTP devices |
| `mtp-files` | List all files on device |
| `mtp-getfile` | Download file from device |
| `mtp-sendfile` | Upload file to device |
| `mtp-delfile` | Delete file from device |
| `mtp-newfolder` | Create directory on device |
| `mtp-connect` | Interactive session |

**Advantages:**
- No FUSE dependency
- Direct libmtp access (same library used by most MTP tools)
- Available via Homebrew: `brew install libmtp`
- Similar pattern to tramp-adb.el (command-based file operations)

**Challenges:**
- No persistent shell session (unlike ADB) — each command is a separate process invocation
- `mtp-files` returns a flat list, not hierarchical — requires parsing
- File IDs are numeric; path-to-ID resolution needs implementation
- No `ls`-like command for a single directory — must parse full file list or use `mtp-connect`

### Alternative: `gio` CLI (works with GVFS on Linux)

```
gio mount mtp://[usb:001,002]/
gio list mtp://[usb:001,002]/
gio copy mtp://[usb:001,002]/file.txt /local/path
```

Not available on macOS, but worth noting for Linux portability.

## 6. Recommended File Name Syntax

```
/mtp:DEVICE:/path/on/device
```

Where DEVICE could be:
- Empty (auto-detect single device): `/mtp::/Internal Storage/DCIM/`
- USB bus location: `/mtp:usb-001-002:/Internal Storage/DCIM/`
- Device serial number: `/mtp:SERIAL:/Internal Storage/DCIM/`
- Friendly name: `/mtp:Pixel_7:/Internal Storage/DCIM/`

**Method name considerations:**
- If GVFS/tramp-gvfs.el is active and handles "mtp", we should either use a different name or conditionally register
- Recommended: use `"mtp"` when `tramp-gvfs-enabled` is nil (macOS, or Linux without GVFS), otherwise use `"mtpfs"` or warn

## 7. Step-by-Step Implementation Guide

### Step 1: Package Skeleton

```elisp
(require 'tramp)

(defgroup mtp nil
  "Access MTP devices via Tramp."
  :group 'tramp)

(defcustom mtp-program "mtp-detect"
  "Program to detect MTP devices."
  :type 'string
  :group 'mtp)

(defconst mtp-method "mtp"
  "Tramp method name for MTP access.")
```

### Step 2: Register the Method

```elisp
(tramp--with-startup
 (add-to-list 'tramp-methods `(,mtp-method))
 (add-to-list 'tramp-default-host-alist `(,mtp-method nil ""))
 (tramp-set-completion-function
  mtp-method '((mtp-parse-device-names ""))))
```

### Step 3: File Name Predicate and Handler

```elisp
(defsubst mtp-file-name-p (vec-or-filename)
  (and-let* ((vec (tramp-ensure-dissected-file-name vec-or-filename))
             ((string= (tramp-file-name-method vec) mtp-method)))))

(defun mtp-file-name-handler (operation &rest args)
  (if-let* ((fn (assoc operation mtp-file-name-handler-alist)))
      (prog1 (save-match-data (apply (cdr fn) args))
        (setq tramp-debug-message-fnh-function (cdr fn)))
    (prog1 (tramp-run-real-handler operation args)
      (setq tramp-debug-message-fnh-function operation))))

(tramp--with-startup
 (tramp-register-foreign-file-name-handler
  #'mtp-file-name-p #'mtp-file-name-handler))
```

### Step 4: Handler Alist (Minimum Viable)

For a read-only initial implementation, these operations need real handlers:
- `file-attributes` — parse `mtp-files` output or cache
- `file-exists-p` — check cached file list
- `file-directory-p` — check cached file list
- `file-local-copy` — use `mtp-getfile` to download to temp file
- `directory-files` / `file-name-all-completions` — parse file listing
- `insert-file-contents` — via `file-local-copy`

Everything else can use `tramp-handle-*` defaults or `ignore`.

For read-write:
- `write-region` — write to temp file, then `mtp-sendfile`
- `delete-file` — `mtp-delfile`
- `make-directory` — `mtp-newfolder`
- `rename-file` / `copy-file` — download + upload (MTP has no server-side copy)

### Step 5: Device Discovery

```elisp
(defun mtp-parse-device-names (_ignore)
  "Return a list of (nil host) tuples for connected MTP devices."
  ;; Parse output of mtp-detect or similar
  ;; Return format matching tramp-adb-parse-device-names
  )
```

### Step 6: Connection/Cache Management

Since MTP has no persistent shell:
- Cache the full file listing on first access
- Invalidate cache on write operations
- Use `tramp-file-property` and `tramp-connection-property` for caching
- Create a dummy process for the connection buffer (like tramp-sshfs does)

```elisp
(defun mtp-maybe-open-connection (vec)
  (unless (tramp-connectable-p vec)
    (throw 'non-essential 'non-essential))
  ;; Create dummy process
  ;; Detect device
  ;; Cache file listing
  ;; Set uid/gid properties
  )
```

## 8. Architecture Decision: Direct vs FUSE

| Factor | Direct (libmtp CLI) | FUSE (go-mtpfs) |
|--------|---------------------|------------------|
| Dependencies | `libmtp` (Homebrew) | `go-mtpfs` + macFUSE |
| macOS support | Good | Requires macFUSE (kernel ext) |
| Implementation effort | High (implement each op) | Low (delegate to local fs) |
| Performance | Per-operation overhead | Mount once, fast local access |
| Reliability | Each command independent | Mount can stall/hang |
| Code complexity | ~500-800 lines | ~200-300 lines |
| User experience | Seamless Tramp integration | Mount point visible in /tmp |

**Recommendation:** Support both approaches:
1. **Primary: Direct approach** using `mtp-tools` or a custom Go/Python bridge — works without macFUSE
2. **Optional: FUSE approach** via `go-mtpfs` when macFUSE is available — simpler, can reuse `tramp-fuse.el` helpers

The package should detect available tools at runtime and use the best available backend.

## 9. Key Tramp APIs to Use

| API | Purpose |
|-----|---------|
| `tramp--with-startup` | Defer registration until tramp.el loads |
| `add-to-list 'tramp-methods` | Register the method |
| `tramp-register-foreign-file-name-handler` | Register predicate + handler |
| `tramp-set-completion-function` | Enable tab completion for device names |
| `with-parsed-tramp-file-name` | Destructure filename into method/host/localname |
| `tramp-make-tramp-file-name` | Construct a Tramp filename |
| `tramp-get-connection-buffer` | Get/create buffer for connection |
| `tramp-get-connection-process` | Get the process for a connection |
| `tramp-set-connection-property` / `tramp-get-connection-property` | Per-connection cache |
| `tramp-set-file-property` / `tramp-get-file-property` / `tramp-flush-file-properties` | Per-file cache |
| `tramp-error` | Signal Tramp-specific errors |
| `tramp-message` | Debug/progress messages (verbosity levels 1-10) |
| `tramp-skeleton-*` | Macro templates for common operations (write-region, delete-file, etc.) |
| `tramp-call-process` | Call external process with Tramp tracing |
| `tramp-process-lines` | Call process and return output lines |

## 10. Existing tramp-mtp Implementations

No standalone `tramp-mtp` package was found in:
- MELPA/ELPA package archives
- GitHub searches
- EmacsWiki
- Emacs mailing lists

The only MTP support is the GVFS-based implementation in `tramp-gvfs.el`, which requires Linux with GNOME/D-Bus. This confirms the need for a standalone macOS-compatible implementation.
