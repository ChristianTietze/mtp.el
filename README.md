# mtp.el

Access MTP devices from Emacs via Tramp on macOS.

Browse, download, upload, rename, and delete files on Android phones, e-ink
tablets, and other MTP devices using Dired and standard Emacs file operations.
Primarily developed for Supernote e-ink tablets.

## Requirements

- **Emacs** 28.1 or later
- **macOS** (where Tramp's built-in GVFS MTP support is unavailable)
- **libmtp** system package:

```sh
brew install libmtp
```

This provides the CLI tools (`mtp-detect`, `mtp-files`, `mtp-getfile`,
`mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`) that mtp.el wraps.

## Installation

Clone into your load path and add to your init file:

```elisp
(add-to-list 'load-path "/path/to/mtp.el/lisp")
(require 'mtp)
```

Or with `use-package`:

```elisp
(use-package mtp
  :load-path "/path/to/mtp.el/lisp"
  :init (require 'mtp-tramp)
  :commands (mtp-jump mtp-list-devices mtp-menu))
```

The `:init` form registers the Tramp `"mtp"` method at startup so
`/mtp:...` file names work before any command is invoked.

## Quick Start

Connect an MTP device via USB, then:

| Command                  | Description                                 |
|--------------------------|---------------------------------------------|
| `M-x mtp-menu`           | Transient menu with all MTP commands        |
| `M-x mtp-browse`         | Open Dired on a connected device            |
| `M-x mtp-jump`           | Jump to a bookmarked folder on a device     |
| `M-x mtp-list-devices`   | Show all connected devices in a buffer      |
| `M-x mtp-disconnect`     | Disconnect a device and flush its cache     |
| `M-x mtp-copy-to-device` | Copy a local file to a device               |
| `M-x mtp-copy-from-device` | Copy a file from a device locally         |

Once inside Dired, all standard file operations work: copy, rename, delete,
create directories, and so on.

## Tramp File Names

Devices are accessed via Tramp with the `mtp` method:

```
/mtp:DEVICE:/path/on/device
```

`DEVICE` is a registered device name or serial number. With a single connected
device, the host can be omitted:

```
/mtp::/Document/notes.pdf
```

Tab completion works for both device names and file paths.

## Configuration

### Named Devices

Register devices by serial number to give them friendly names:

```elisp
(setq mtp-known-devices
      '(("0123456789ABCDEF"
         :name "Supernote"
         :bookmarks (("Documents" . "/Document/")
                     ("Notes"     . "/Note/")
                     ("Exports"   . "/EXPORT/")))))
```

This lets you use `/mtp:Supernote:/Document/` instead of the raw serial.

### Bookmarks

Per-device bookmarks are shown by `mtp-jump`. The default set targets
Supernote folder conventions:

| Bookmark    | Path           |
|-------------|----------------|
| Documents   | `/Document/`   |
| Notes       | `/Note/`       |
| Exports     | `/EXPORT/`     |
| Inbox       | `/INBOX/`      |
| Templates   | `/MyStyle/`    |
| Screenshots | `/SCREENSHOT/` |

Override globally with `mtp-default-bookmarks` or per-device via the
`:bookmarks` property in `mtp-known-devices`.

### Default Device

Skip device selection prompts by setting a default:

```elisp
(setq mtp-default-device "Supernote")
```

### CLI Tool Paths

If libmtp tools aren't on your `PATH`, point to them explicitly:

```elisp
(setq mtp-detect-program "/opt/homebrew/bin/mtp-detect")
```

Available variables: `mtp-detect-program`, `mtp-files-program`,
`mtp-getfile-program`, `mtp-sendfile-program`, `mtp-delfile-program`,
`mtp-newfolder-program`.

## Device List Buffer

`M-x mtp-list-devices` opens a buffer showing connected devices with model,
manufacturer, serial, and storage information.

| Key   | Action                    |
|-------|---------------------------|
| `RET` | Browse device at point    |
| `g`   | Refresh the device list   |
| `d`   | Disconnect device at point|

## Limitations

- **One session per device** -- MTP locks devices to a single connection.
  Close other MTP clients (Android File Transfer, etc.) before connecting.
- **No move operation** -- MTP's `MoveObject` is unsupported on most devices.
  Rename is implemented as copy + delete.
- **File size required before upload** -- files are staged to a temp file
  before transfer. Large files need sufficient temp space.
- **Ephemeral object handles** -- device handles reset on reconnection. The
  file tree is re-cached on each connect.
- **No symbolic links** -- MTP has no symlink concept.
- **Delete is permanent** -- MTP has no trash; `delete-file` is irreversible.

## GVFS Compatibility

On Linux systems where `tramp-gvfs.el` is active, mtp.el registers as method
`mtpfs` instead of `mtp` to avoid conflicts. File names become
`/mtpfs:DEVICE:/path`. On macOS (the primary target), this is not an issue.

## Development

```sh
make all        # byte-compile + lint + test
make compile    # byte-compile (warnings are errors)
make lint       # package-lint + checkdoc
make test       # ERT unit tests (212 tests)
make test-integ # integration tests with a real device
make test-integ-tmux # integration tests in a tmux session with log capture
make clean      # remove .elc files
```

Tested on Emacs 28.2, 29.4, and 30.2.

## Linux USB E2E Recipe

For contributors validating real-device Linux behavior (USB passthrough +
terminal Emacs), see:

- [docs/linux-qemu-usb-recipe.md](docs/linux-qemu-usb-recipe.md)

## License

GPL-3.0-or-later. See [COPYING](COPYING).
