# MTP Protocol Research

## 1. Protocol Fundamentals

### What is MTP?

The Media Transfer Protocol (MTP) is a protocol for transferring media files between a host computer (the "initiator") and a portable device (the "responder"). Originally developed by Microsoft as an extension to PTP (Picture Transfer Protocol, ISO 15740), MTP was standardized as a USB device class in 2008 by the USB Implementers Forum.

MTP is the default file transfer protocol used by Android devices (since Android 4.4 KitKat) and many e-ink tablets including the Supernote series.

### Relationship to PTP

MTP is built on top of PTP (Picture Transfer Protocol):
- PTP was designed for digital cameras (ISO 15740)
- MTP extends PTP with support for general file types, metadata, and DRM
- MTP uses the same USB class code (0x06 Still Image) with subclass 0x01
- MTP adds ~50 additional operation codes and object properties beyond PTP
- Both use the same transaction/session model

### Transport Layers

**USB Transport (primary):**
- Uses USB Still Image class (bInterfaceClass = 0x06)
- Three endpoints: Bulk-In, Bulk-Out, and Interrupt-In
- Bulk endpoints carry data and command/response containers
- Interrupt endpoint delivers asynchronous events (device removed, storage changed)

**MTP/IP (network transport):**
- MTP over IP was added in the MTP 1.1 specification
- Uses TCP for command/data and UDP for events
- Rarely implemented outside of WiFi-enabled cameras
- Not relevant for Supernote (USB-only)

### Protocol Operations

MTP defines operations using numeric operation codes. Key operations:

| Operation | Code | Description |
|-----------|------|-------------|
| OpenSession | 0x1002 | Open a session with the device |
| CloseSession | 0x1003 | Close the session |
| GetDeviceInfo | 0x1001 | Get device capabilities and info |
| GetStorageIDs | 0x1004 | List available storage areas |
| GetStorageInfo | 0x1005 | Get info about a storage area |
| GetNumObjects | 0x1006 | Count objects (optionally filtered) |
| GetObjectHandles | 0x1007 | List object handles in a storage/folder |
| GetObjectInfo | 0x1008 | Get metadata for an object |
| GetObject | 0x1009 | Download an object (file) |
| SendObjectInfo | 0x100C | Prepare to send an object |
| SendObject | 0x100D | Upload object data |
| DeleteObject | 0x100B | Delete an object |
| MoveObject | 0x1019 | Move object to different parent |
| CopyObject | 0x101A | Copy object (device-side) |
| GetPartialObject | 0x101B | Read a portion of an object |

### Object Model

MTP uses an object-based model, not a filesystem model:

- **Storage IDs**: Each storage area (internal, SD card) has a numeric ID
- **Object Handles**: Every file and folder has a unique 32-bit handle within a session
- **Parent Association**: Objects reference their parent folder's handle (0xFFFFFFFF for root)
- **Object Format Codes**: Indicate file type (folder = 0x3001, undefined = 0x3000, etc.)
- **No paths**: The protocol operates on object handles, not file paths. Path-to-handle resolution must be done by the initiator by walking the object tree.

### Session Model

- A session must be opened before any operations
- Only one session at a time per device (typically)
- The device may lock storage while a session is active
- Object handles are only valid within a session

## 2. libmtp — The C Library

### Overview

libmtp is the primary open-source MTP initiator library, used by virtually all Linux MTP tools.

- **Version**: 1.1.22 (current stable, available via Homebrew)
- **License**: LGPL-2.1-or-later
- **Dependencies**: libusb (1.0)
- **Platforms**: POSIX systems (Linux, macOS, BSD)
- **Source**: https://libmtp.sourceforge.net/

libmtp is "closer to the actual protocol and does not provide the same abstraction [as libgphoto2], instead it relies on numeric identifiers for 'objects' on the device."

### macOS Availability

```
brew install libmtp
```

This installs:
- Library: `/opt/homebrew/lib/libmtp.dylib`
- Headers: `/opt/homebrew/include/libmtp.h`
- CLI tools: 22 command-line utilities in `/opt/homebrew/bin/`
- Dependency: libusb (already installed at `/opt/homebrew/Cellar/libusb/1.0.29/`)

### Key API Functions

**Initialization:**
- `LIBMTP_Init()` — Initialize the library
- `LIBMTP_Set_Debug(int)` — Set debug level

**Device Detection:**
- `LIBMTP_Detect_Raw_Devices(LIBMTP_raw_device_t**, int*)` — Detect connected MTP devices
- `LIBMTP_Open_Raw_Device(LIBMTP_raw_device_t*)` → `LIBMTP_mtpdevice_t*` — Open a specific device
- `LIBMTP_Open_Raw_Device_Uncached(...)` — Open without pre-caching all metadata
- `LIBMTP_Get_Friendlyname(dev)` → `char*` — Get device friendly name
- `LIBMTP_Get_Modelname(dev)` → `char*` — Get model name
- `LIBMTP_Get_Serialnumber(dev)` → `char*` — Get serial number
- `LIBMTP_Release_Device(dev)` — Close and release device

**Storage:**
- `LIBMTP_Get_Storage(dev, sortby)` — Enumerate storage areas
- Access via `dev->storage` linked list of `LIBMTP_devicestorage_t`

**File/Folder Listing:**
- `LIBMTP_Get_Filelisting_With_Callback(dev, callback, data)` → `LIBMTP_file_t*` — Get all files (flat list)
- `LIBMTP_Get_Files_And_Folders(dev, storage_id, parent_id)` → `LIBMTP_file_t*` — List files in a specific folder
- `LIBMTP_Get_Folder_List(dev)` → `LIBMTP_folder_t*` — Get folder tree
- `LIBMTP_Get_Folder_List_For_Storage(dev, storage_id)` — Get folders for one storage

**File Transfer:**
- `LIBMTP_Get_File_To_File(dev, object_id, path, callback, data)` — Download file to local path
- `LIBMTP_Get_File_To_Handler(dev, object_id, handler, data, callback, cbdata)` — Download to handler function
- `LIBMTP_Send_File_From_File(dev, path, filedata, callback, data)` — Upload file from local path
- `LIBMTP_Send_File_From_Handler(dev, handler, data, filedata, callback, cbdata)` — Upload from handler

**File Management:**
- `LIBMTP_Delete_Object(dev, object_id)` — Delete a file or empty folder
- `LIBMTP_Create_Folder(dev, name, parent_id, storage_id)` — Create a folder
- `LIBMTP_Set_File_Name(dev, file, newname)` — Rename a file
- `LIBMTP_Set_Folder_Name(dev, folder, newname)` — Rename a folder
- `LIBMTP_Move_Object(dev, object_id, storage_id, parent_id)` — Move object
- `LIBMTP_Copy_Object(dev, object_id, storage_id, parent_id)` — Copy object (device-side)

**Object Properties:**
- `LIBMTP_Get_File_To_File_Descriptor(dev, object_id, fd, callback, data)` — Download to fd
- `LIBMTP_Get_Filemetadata(dev, object_id)` → `LIBMTP_file_t*` — Get single file's metadata

### Key Data Structures

```c
typedef struct LIBMTP_file_struct {
    uint32_t item_id;
    uint32_t parent_id;
    uint32_t storage_id;
    char *filename;
    uint64_t filesize;
    LIBMTP_filetype_t filetype;
    time_t modificationdate;
    struct LIBMTP_file_struct *next;
} LIBMTP_file_t;

typedef struct LIBMTP_folder_struct {
    uint32_t folder_id;
    uint32_t parent_id;
    uint32_t storage_id;
    char *name;
    struct LIBMTP_folder_struct *sibling;
    struct LIBMTP_folder_struct *child;
} LIBMTP_folder_t;

typedef struct LIBMTP_devicestorage_struct {
    uint32_t id;
    uint16_t StorageType;
    uint16_t FilesystemType;
    uint16_t AccessCapability;
    uint64_t MaxCapacity;
    uint64_t FreeSpaceInBytes;
    uint64_t FreeSpaceInObjects;
    char *StorageDescription;
    char *VolumeIdentifier;
    struct LIBMTP_devicestorage_struct *next, *prev;
} LIBMTP_devicestorage_t;

typedef struct LIBMTP_raw_device_struct {
    LIBMTP_device_entry_t device_entry;
    uint32_t bus_location;
    uint8_t devnum;
} LIBMTP_raw_device_t;
```

### Device Support

Device compatibility is maintained in `src/music-players.h`. Devices are identified by USB vendor/product IDs. Unknown devices may still work if they advertise the MTP USB class. The library includes device-specific flags for quirky implementations.

## 3. CLI Tools (mtp-tools)

### Available Commands

Installed via `brew install libmtp`, the `mtp-tools` package provides 22 commands:

| Command | Purpose | Arguments |
|---------|---------|-----------|
| `mtp-detect` | Detect and dump device info | None |
| `mtp-files` | List all files on device | None |
| `mtp-folders` | List all folders on device | None |
| `mtp-filetree` | List files in tree format | None |
| `mtp-getfile` | Download file from device | `<object_id> <local_path>` |
| `mtp-sendfile` | Upload file to device | `<local_path> <parent_id> <storage_id>` |
| `mtp-delfile` | Delete file from device | `<object_id>` |
| `mtp-newfolder` | Create folder on device | `<name> <parent_id> <storage_id>` |
| `mtp-connect` | Interactive session | None |
| `mtp-emptyfolders` | List empty folders | None |
| `mtp-format` | Format device storage | None |
| `mtp-reset` | Reset device | None |
| `mtp-albums` | List albums | None |
| `mtp-albumart` | Get/set album art | Various |
| `mtp-tracks` | List tracks | None |
| `mtp-playlists` | List playlists | None |
| `mtp-getplaylist` | Get playlist | `<playlist_id>` |
| `mtp-newplaylist` | Create playlist | Various |
| `mtp-sendtr` | Send track with metadata | Various |
| `mtp-thumb` | Get thumbnail | `<object_id>` |
| `mtp-trexist` | Check if track exists | Various |
| `mtp-hotplug` | Generate udev rules | None |

### Output Format Analysis

**`mtp-files` output format:**
```
   File ID: 1234
   Filename: document.pdf
   File size 5242880 (5120 KB) bytes
   Parent ID: 567
   Storage ID: 0x00010001
   Filetype: unknown
```

This output is machine-parseable but verbose. Each file entry is separated by blank lines. Key fields can be extracted with regex.

**`mtp-folders` output format:**
```
 Folder ID: 1
  Folder name: Internal shared storage
  Storage ID: 0x00010001
  Parent ID: 0
   Folder ID: 2
    Folder name: DCIM
    Storage ID: 0x00010001
    Parent ID: 1
```

Indentation indicates hierarchy.

**`mtp-detect` output:**
Verbose device information dump including vendor/product names, serial number, storage info, and supported operations. Very useful for device identification.

### Limitations of mtp-tools

1. **No path-based access**: All operations use numeric object IDs, not file paths
2. **No single-directory listing**: `mtp-files` dumps ALL files on device; no per-directory listing
3. **No persistent connection**: Each command opens and closes the device
4. **Output is human-readable**: Not designed for machine parsing (but parseable with effort)
5. **No JSON/structured output**: Would need wrapper for reliable parsing
6. **Single-device assumption**: Most commands auto-detect one device; no explicit device selection

### `mtp-connect` Interactive Mode

`mtp-connect` provides an interactive shell with commands:
- `help` — Show commands
- `ls` — List files in current directory (but actually lists ALL files)
- `cd <folder_id>` — Change to folder by ID
- `get <file_id> <local_path>` — Download file
- `put <local_path>` — Upload file to current folder
- `delete <object_id>` — Delete object
- `mkdir <name>` — Create folder

This is the closest to a usable interface, but still uses object IDs for navigation.

## 4. Alternative CLI Tools

### FUSE-Based (Mount as Filesystem)

**jmtpfs** (Linux only):
- FUSE filesystem using libmtp
- `jmtpfs /mount/point` to mount
- Not available for macOS via Homebrew

**simple-mtpfs** (Linux only):
- Another FUSE MTP filesystem
- Homebrew formula exists but requires Linux (`Requirements: Linux`)
- A macFUSE-compatible fork exists: `gromgit/fuse/simple-mtpfs-mac`

**go-mtpfs** (unmaintained):
- Written in Go, custom MTP implementation (not using libmtp)
- Unmaintained since 2020
- No Homebrew formula available

### macOS-Specific

**OpenMTP** (installed on this machine):
- GUI application at `/Applications/OpenMTP.app`
- Open-source: https://github.com/nicferrier/openmtp
- Does NOT provide a CLI interface
- Uses its own MTP implementation

**Android File Transfer** (Google):
- Intel-only (requires Rosetta 2)
- Provides GUI only
- Deprecated/unmaintained
- Some forks add CLI support (`aft-mtp-cli`) but unreliable

### `gio` (GLib I/O)

`gio` is installed on this machine (`/opt/homebrew/bin/gio`) via GLib from Homebrew. However:
- On macOS, `gio` lacks the GVFS MTP backend
- `gio mount -l` shows no MTP mount capability
- MTP support requires `gvfs-mtp` which depends on Linux kernel USB device access
- **Not usable for MTP on macOS**

## 5. macOS-Specific Considerations

### USB Device Access

- macOS uses IOKit for USB device access, not /dev/bus/usb
- libusb (installed: 1.0.29) abstracts this, providing cross-platform USB access
- libmtp builds cleanly on macOS via Homebrew and uses libusb
- No kernel extension needed for basic USB access through libusb

### macFUSE

- Required for FUSE-based MTP tools (jmtpfs, simple-mtpfs)
- Requires a third-party kernel extension with security implications
- Must be explicitly enabled in System Settings > Privacy & Security
- Not installed on this machine
- Adds significant installation complexity for users

### Competing Applications

When another application (OpenMTP, Android File Transfer) has an MTP device open, libmtp cannot access it simultaneously. MTP allows only one session at a time. Users must close other MTP applications before using our tool.

### Emacs Build Details

This machine runs:
- Emacs 30.2 (emacs-plus@30, built from source)
- macOS Darwin 25.2.0 (aarch64-apple-darwin)
- Dynamic module support: **enabled** (`module-load` available, suffix `.dylib`)
- Built with: `--with-xwidgets --with-imagemagick`

## 6. Interfacing from Emacs Lisp

### Approach A: Subprocess (CLI Tools)

Call `mtp-*` commands as subprocesses using `call-process` or `process-lines`.

**Pros:**
- No compilation needed
- Pure Elisp implementation
- Easy to debug (can run commands manually)
- Follows proven tramp-adb.el pattern

**Cons:**
- Each operation spawns a new process and opens/closes the USB device
- Parsing human-readable output is fragile
- No per-directory listing (`mtp-files` dumps all files)
- Path-to-ID resolution must be implemented in Elisp
- Significant latency per operation (USB device open/close)

**Mitigation strategy:**
- Cache the full file listing on first access
- Resolve paths to object IDs using cached data
- Invalidate cache on write operations
- Use `mtp-getfile`/`mtp-sendfile` for file transfers (take object IDs)

### Approach B: Emacs Dynamic Module

Write a C module that links directly against libmtp and exposes functions to Elisp.

**Pros:**
- Direct libmtp access — full API available
- Single persistent device connection (no open/close per operation)
- Can list single directories efficiently (`LIBMTP_Get_Files_And_Folders`)
- No output parsing needed
- Best performance
- Can implement path-to-ID resolution in C efficiently

**Cons:**
- Requires C compilation
- Module must be compiled for each platform/architecture
- More complex development and debugging
- Users need libmtp headers and a C compiler to build
- Potential stability issues (C bugs can crash Emacs)

**Module API sketch:**

```c
#include "emacs-module.h"
#include <libmtp.h>

int plugin_is_GPL_compatible;

static LIBMTP_mtpdevice_t *current_device = NULL;

static emacs_value
mtp_detect_devices(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data)
{
    LIBMTP_raw_device_t *rawdevices;
    int numrawdevices;
    LIBMTP_Detect_Raw_Devices(&rawdevices, &numrawdevices);

    emacs_value list = env->intern(env, "nil");
    for (int i = numrawdevices - 1; i >= 0; i--) {
        emacs_value device_info = env->funcall(env, env->intern(env, "list"), 3,
            (emacs_value[]){
                env->make_string(env, rawdevices[i].device_entry.vendor, strlen(rawdevices[i].device_entry.vendor)),
                env->make_integer(env, rawdevices[i].bus_location),
                env->make_integer(env, rawdevices[i].devnum)
            });
        list = env->funcall(env, env->intern(env, "cons"), 2,
            (emacs_value[]){device_info, list});
    }
    free(rawdevices);
    return list;
}

static emacs_value
mtp_list_files(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data)
{
    if (!current_device) {
        env->non_local_exit_signal(env, env->intern(env, "error"),
            env->make_string(env, "No MTP device connected", 23));
        return env->intern(env, "nil");
    }

    uint32_t storage_id = env->extract_integer(env, args[0]);
    uint32_t parent_id = env->extract_integer(env, args[1]);

    LIBMTP_file_t *files = LIBMTP_Get_Files_And_Folders(current_device, storage_id, parent_id);
    emacs_value list = env->intern(env, "nil");

    LIBMTP_file_t *file = files;
    while (file != NULL) {
        emacs_value entry = env->funcall(env, env->intern(env, "list"), 5,
            (emacs_value[]){
                env->make_integer(env, file->item_id),
                env->make_string(env, file->filename, strlen(file->filename)),
                env->make_integer(env, file->filesize),
                env->make_integer(env, file->filetype == LIBMTP_FILETYPE_FOLDER ? 1 : 0),
                env->make_integer(env, file->modificationdate)
            });
        list = env->funcall(env, env->intern(env, "cons"), 2,
            (emacs_value[]){entry, list});
        LIBMTP_file_t *next = file->next;
        LIBMTP_destroy_file_t(file);
        file = next;
    }
    return list;
}

int
emacs_module_init(struct emacs_runtime *ert)
{
    emacs_env *env = ert->get_environment(ert);

    emacs_value fset = env->intern(env, "fset");

    emacs_value sym, func;

    sym = env->intern(env, "mtp--detect-devices");
    func = env->make_function(env, 0, 0, mtp_detect_devices, NULL, NULL);
    env->funcall(env, fset, 2, (emacs_value[]){sym, func});

    sym = env->intern(env, "mtp--list-files");
    func = env->make_function(env, 2, 2, mtp_list_files, NULL, NULL);
    env->funcall(env, fset, 2, (emacs_value[]){sym, func});

    emacs_value provide = env->intern(env, "provide");
    emacs_value feature = env->intern(env, "mtp-core");
    env->funcall(env, provide, 1, &feature);

    return 0;
}
```

**Building on macOS:**
```sh
brew install libmtp
cc -shared -fpic -o mtp-core.dylib mtp-core.c \
  $(pkg-config --cflags --libs libmtp) \
  -I/opt/homebrew/include
```

### Approach C: Custom Bridge Process

Write a small persistent process (in C, Go, or Python) that stays connected to the MTP device and accepts commands over stdin/stdout (or a Unix socket). Emacs communicates with this process.

**Pros:**
- Persistent device connection (like Approach B)
- Can use structured output (JSON) for reliable parsing
- Crashes don't take down Emacs
- Can be written in any language (Go, Python, C)
- Process can be restarted if it crashes

**Cons:**
- Additional process to manage
- IPC protocol design needed
- Go or Python would add runtime dependencies
- C bridge still needs libmtp

**Protocol sketch (JSON over stdin/stdout):**
```
→ {"op":"detect"}
← {"devices":[{"name":"Supernote A5X","bus":1,"dev":3,"serial":"ABC123"}]}

→ {"op":"open","bus":1,"dev":3}
← {"ok":true}

→ {"op":"list","storage":65537,"parent":0}
← {"files":[{"id":1,"name":"Document","size":0,"type":"folder","mtime":1700000000},...]}

→ {"op":"get","id":1234,"path":"/tmp/file.pdf"}
← {"ok":true,"size":5242880}

→ {"op":"put","path":"/tmp/new.pdf","parent":567,"storage":65537,"name":"new.pdf"}
← {"ok":true,"id":1235}

→ {"op":"delete","id":1234}
← {"ok":true}

→ {"op":"mkdir","name":"NewFolder","parent":567,"storage":65537}
← {"ok":true,"id":1236}

→ {"op":"close"}
← {"ok":true}
```

### Approach D: FUSE Mount + TRAMP-FUSE

Mount the MTP device via a FUSE tool, then use `tramp-fuse.el` helpers to delegate operations to the local mount point.

**Pros:**
- Minimal Elisp implementation (~200 lines)
- Can reuse `tramp-fuse.el` infrastructure
- Standard file operations just work
- Good performance for browsing

**Cons:**
- Requires macFUSE kernel extension on macOS
- FUSE mount can stall or hang
- No available FUSE MTP tool works reliably on macOS
- Additional dependency (macFUSE + MTP FUSE tool)
- Mount/unmount lifecycle management

### Approach Comparison

| Factor | A: Subprocess | B: Dynamic Module | C: Bridge Process | D: FUSE |
|--------|--------------|-------------------|-------------------|---------|
| Dependencies | libmtp CLI | libmtp + C compiler | libmtp + bridge | macFUSE + FUSE tool |
| macOS compat | Good | Good | Good | Poor |
| Performance | Poor (open/close per op) | Best | Good | Good |
| Complexity | Medium | High | Medium | Low |
| Reliability | Good | Risk (C crash = Emacs crash) | Good | Poor (mount hangs) |
| Dir listing | All-or-nothing | Per-directory | Per-directory | Per-directory |
| Persistent conn | No | Yes | Yes | Yes (mount) |
| Pure Elisp | Yes | No | Mostly | Yes |
| User install | `brew install libmtp` | Build step required | Build/install bridge | macFUSE + tool |

## 7. Recommended Approach

### Primary: Approach C — Custom Bridge Process (in C)

A small C program (`mtp-bridge`) that:
1. Links against libmtp
2. Accepts JSON commands on stdin
3. Returns JSON responses on stdout
4. Maintains a persistent device connection
5. Can be pre-compiled and distributed as a binary

**Rationale:**
- **Best balance of performance and safety**: Persistent connection without risking Emacs crashes
- **Structured output**: JSON parsing is reliable and well-supported in Emacs (`json-parse-string`)
- **Single dependency**: Only needs libmtp (available via Homebrew)
- **Cross-platform**: Same approach works on macOS and Linux
- **Debuggable**: Can test the bridge independently of Emacs
- **Distributable**: Can ship pre-compiled binaries for common platforms

### Fallback: Approach A — Direct CLI (mtp-tools)

When the bridge isn't available, fall back to calling `mtp-*` commands directly:
- Cache the file listing from `mtp-files` on first access
- Use `mtp-getfile`/`mtp-sendfile` for transfers
- Higher latency but zero compilation required

### Implementation Architecture

```
┌─────────────────────────┐
│     mtp.el (Elisp)      │
│  - Tramp integration    │
│  - Path ↔ ID resolution │
│  - File property cache  │
│  - Dired support        │
└────────┬────────────────┘
         │ JSON over stdin/stdout
         │ (or fallback: call-process)
┌────────▼────────────────┐
│   mtp-bridge (C)        │
│  - Persistent connection│
│  - libmtp wrapper       │
│  - JSON protocol        │
└────────┬────────────────┘
         │ libusb
┌────────▼────────────────┐
│   MTP Device (USB)      │
│  (Supernote, Android)   │
└─────────────────────────┘
```

## 8. Supernote-Specific Information

### Connection Method

Supernote tablets (A5X, A6X2, Nomad) connect via standard USB MTP:
- USB-C cable connection
- Device appears as standard MTP responder
- Compatible with all MTP tools (libmtp, OpenMTP, Android File Transfer)

### File System Structure

Typical Supernote storage layout:
```
Internal Storage/
├── EXPORT/          (exported PDFs, PNGs)
├── MyStyle/         (custom templates, fonts)
├── Note/            (note files, .note format)
├── Document/        (imported PDFs, EPUBs)
├── INBOX/           (Supernote Partner app sync)
├── Screenshot/      (screenshots)
└── Fonts/           (custom fonts)
```

### Known Considerations

- Supernote uses standard MTP without vendor extensions
- `.note` files are Supernote's proprietary format (binary)
- The device advertises a single internal storage (no SD card)
- File transfer speeds are typical for MTP (slower than mass storage)
- Device must be unlocked and connected for MTP access
- Only one MTP session at a time (close OpenMTP before using our tool)

## 9. Existing Emacs MTP Support

### tramp-gvfs.el (Built-in, Linux Only)

Emacs includes MTP support via `tramp-gvfs.el`:
- Method name: `"mtp"`
- Requires: GVFS, D-Bus, running gvfsd-fuse (Linux GNOME desktop)
- **Not available on macOS** (no GVFS)
- Syntax: `/mtp:host:/path`

### No Standalone Package Exists

Searches across MELPA, ELPA, GitHub, and EmacsWiki found no standalone MTP package for Emacs. The only MTP-related Emacs code is the GVFS integration in `tramp-gvfs.el`.

This confirms the need for a standalone, macOS-compatible MTP implementation.

## 10. Key Design Decisions

### Method Name

Since `tramp-gvfs.el` already uses `"mtp"`:
- Use `"mtp"` when GVFS is not enabled (macOS, Linux without GNOME)
- Check `(bound-and-true-p tramp-gvfs-enabled)` and only register when false
- This provides transparent support: `/mtp::/path` works on both platforms

### Path Resolution

MTP operates on object IDs, not paths. The package must:
1. On first access, fetch the file listing for the relevant storage/directory
2. Build a path → object ID mapping (cached)
3. Invalidate affected portions of the cache on write operations
4. The bridge process can maintain this mapping for efficiency

### Caching Strategy

- Cache directory listings per storage/parent combination
- Use Tramp's `tramp-set-file-property` / `tramp-get-file-property` for per-file caching
- Use `tramp-set-connection-property` for device-level info
- Invalidate cache on: write-region, delete, mkdir, rename
- Optional: periodic refresh (configurable)
