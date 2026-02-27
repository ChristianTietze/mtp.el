# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.1.0] - 2026-02-27

### Added

- Optional C dynamic module backend caching: full object tree cached on
  connect for O(1) reads, with write-through invalidation
- `mtp-send` strict uint32 ID validation to reject malformed input

### Fixed

- Module backend `get-file` argument misalignment in `copy-file` handler
  (device-to-local and device-to-device paths passed wrong positional args)
- Tilde expansion and uid/gid for Vertico/Marginalia compatibility
- Module `delete-call` argument ordering
- Module allocation and cleanup error paths hardened
- Dead `module-collect-descendants` removed; stale test mocks fixed
- README use-package example and command table updated

## [1.0.0] - 2026-02-16

Initial release. MTP device access from Emacs via Tramp integration, targeting
macOS and systems without GVFS.

### Added

- Tramp integration registering the `mtp` method (`/mtp:DEVICE:/path`) with
  conditional registration when `tramp-gvfs` is not active
- Full Tramp handler alist: `file-exists-p`, `file-attributes`,
  `directory-files-and-attributes`, `file-name-all-completions`,
  `copy-file`, `rename-file`, `delete-file`, `delete-directory`,
  `make-directory`, `write-region`, `file-local-copy`, `file-system-info`,
  `file-readable-p`, `file-writable-p`, `file-executable-p`
- CLI backend using libmtp tools (`mtp-detect`, `mtp-getfile`,
  `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`) with `rx`-based output
  parsing
- Optional C dynamic module backend linking directly to libmtp for better
  performance, with automatic fallback to CLI when not compiled
- Backend dispatch layer (`mtp-backend-type`) auto-detecting module
  availability at load time, overridable via `customize`
- `mtp-folders` parsing for directory listing via `mtp-connect -r`
- Transparent multi-storage support (module backend merges all storages
  into a single directory tree)
- Full file listing cached on first access; all read operations served
  from cache, write operations invalidate and re-fetch
- `mtp-browse` command opening Dired on the device root
- `mtp-jump` command for quick navigation to Supernote bookmark directories
  (Document/, Note/, EXPORT/, INBOX/, MyStyle/, SCREENSHOT/)
- `mtp-list-devices` command with `tabulated-list-mode` buffer showing
  connected device info
- `mtp-disconnect` command for explicit session teardown
- `mtp-menu` transient menu grouping all interactive commands
- `mtp-device-info` command displaying detailed device properties
- Known devices registry (`mtp-known-devices`) mapping serials to friendly
  names for multi-device setups
- `mtp-device-connected-p` predicate for programmatic device checks
- `mtp-send` C helper tool for subdirectory uploads (works around
  `mtp-sendfile` flat-upload limitation)
- Session lock detection and device-disconnected error handling across
  both backends
- Edge case hardening: Unicode filenames, filenames with spaces and quotes,
  zero-byte files, very long filenames, storage-full errors
- Load-time dependency check for `mtp-detect` availability
- `mtp-module-debug-level` defcustom for libmtp debug output (bitfield:
  PTP, USB, data)
- Integration test harness using named Emacs daemons driven by
  `emacsclient -e`, with device-specific expectation files
- Visual test harness using tmux for TUI snapshot testing: captures
  terminal frames, asserts on rendered buffer content
- Interactive debug init (`dev/interactive-debug-init.el`) with timestamped
  message logging to disk, kill-emacs hook dumping tramp-debug, backtrace,
  and messages buffers
- Device inspection tool (`tools/mtp-inspect.sh`) for raw device
  diagnostics
- 210 ERT unit tests with `cl-letf` mocking, fixture data from real device
  sessions
- Emacs 28.1+ compatibility (no `tramp-skeleton-*` macros)
- Makefile with targets for compile, lint (package-lint + checkdoc), test,
  module build, integration tests, and visual tests
- Forgejo Actions CI configuration

### Fixed

- `mtp-detect` parser rewritten for real libmtp 1.1.22 output format
- Missing `-n` flag on `mtp-delfile` invocation
- Storage-id correction for folders returned by `mtp-folders`
- Directory type preserved when merging duplicate object IDs across
  storages
- Module `resolve-path` argument order and return value extraction
- Folder type detection via folder list cross-reference in C module
- Root listing filtered by `parent_id` with folders synthesized from
  object tree
- Serial number extraction using actual LIBMTP device info instead of
  VID:PID database
- File-error signal data wrapped in list per Emacs convention
- Tramp handler compatibility: missing handler entries, `id-format`
  support, recursion guard
- Duplicate file prevention: existing files deleted before upload
- `file-local-copy` using local temp file instead of remote path
- Correct inode (object-id) and device (0) in `file-attributes`
- `LIBMTP_file_t` deallocation standardized on `LIBMTP_destroy_file_t`

[Unreleased]: https://codeberg.org/ctietze/mtp.el/compare/v1.1.0...HEAD
[1.1.0]: https://codeberg.org/ctietze/mtp.el/compare/v1.0.0...v1.1.0
[1.0.0]: https://codeberg.org/ctietze/mtp.el/releases/tag/v1.0.0
