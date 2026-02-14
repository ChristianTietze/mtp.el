# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

mtp.el is an Emacs Lisp package providing MTP (Media Transfer Protocol) device access from Emacs, primarily targeting macOS where Tramp's built-in GVFS-based MTP support is unavailable. The primary use case is file management on Supernote e-ink tablets via USB.

## Architecture

Four-layer design:

- **mtp.el** — Public API: interactive commands (`mtp-browse`, `mtp-list-devices`, `mtp-jump`, `mtp-menu`), customization group, device discovery, transient menu
- **mtp-tramp.el** — Tramp integration: registers `"mtp"` method (when GVFS is not active), implements file operation handler alist following `tramp-adb.el` patterns. File name syntax: `/mtp:DEVICE:/path/on/device`
- **mtp-backend.el** — Backend dispatch layer with dual backend support: dispatches operations to either the dynamic module or CLI tools based on `mtp-backend-type` (auto-detected at load time). CLI backend uses `libmtp` tools (`mtp-detect`, `mtp-getfile`, `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`)
- **mtp-module.el** / **mtp-module.c** — Optional dynamic module: C code linking directly to `libmtp` for better performance, with an Elisp loader shim. Falls back gracefully to CLI when not compiled

The key reference implementation is `tramp-adb.el` at `/opt/homebrew/Cellar/emacs-plus@30/30.2/share/emacs/30.2/lisp/net/tramp-adb.el`. All Tramp source is under that `net/` directory.

## Development Commands

All `make` targets use `--init-directory=$(CURDIR)/dev` to isolate from user config.

```sh
make all            # compile + lint + test
make compile        # byte-compile with byte-compile-error-on-warn
make lint           # package-lint + checkdoc
make test           # ERT batch tests (pattern: ^mtp-test-)
make test-integ     # integration tests with real device (named daemon + emacsclient -e)
make module         # build C dynamic module (requires libmtp)
make check-module   # verify compiled module loads and reports backend info
make tools          # build tools/mtp-send helper binary
make clean          # remove .elc files and compiled binaries
```

Run a single test:

```sh
emacs --batch --init-directory=dev -l ert -l test/test-helper.el -l test/mtp-test.el --eval '(ert-run-tests-batch-and-exit "^mtp-test-parse-detect")'
```

After each task, run `make all`. All three (compile + lint + test) must pass before proceeding.

## Key Technical Constraints

- MTP is object-handle-based, not path-based — the backend must resolve paths to 32-bit handles by walking the object tree
- Only one MTP session per device at a time
- Object handles are ephemeral (not stable across reconnections)
- `MoveObject` is often unsupported on Android MTP — implement rename as copy + delete
- File size must be declared before upload (no streaming writes)
- `tramp-gvfs.el` also claims the `"mtp"` method name — register conditionally on `tramp-gvfs-enabled` being nil
- `tramp-skeleton-*` macros (Emacs 29+) are NOT used — all handlers implement boilerplate manually for Emacs 28.1 compatibility

## Known Limitations

- **Single storage per device**: Only the first storage is used at connection time. Multi-storage devices (internal + SD card) expose only the primary storage through the module backend. The CLI backend partially handles this because `mtp-files` returns per-object storage-ids across all storages, but root operations still use the device-level storage-id. To fully support multi-storage: pass `storage_id=0` to `LIBMTP_Get_Files_And_Folders` for cross-storage listing, and use the parent object's storage-id for write operations.

## C Module Error Handling

C dynamic modules cannot safely throw Elisp errors for all failure modes. Use a two-layer defense:

- **Elisp layer** (mtp-backend.el): validate all inputs before calling C, signal `error` with a descriptive message. This is the user-facing boundary.
- **C layer** (mtp-module.c): `assert()` the same preconditions as crash-on-bug guards for programming errors that should never be reachable from user input.

Every `assert()` in C must have a corresponding defensive check on the Elisp side. Use `env->non_local_exit_signal()` for runtime errors from libmtp (device disconnected, object not found), not for precondition violations.

## Caching Architecture

Full file listing cached on first access via `mtp-files`. All read operations served from cache. Write operations invalidate and re-fetch.

Tramp connection properties (per device):
- `"mtp-device"` — device plist
- `"mtp-object-tree"` — hash-table: object-id → object plist
- `"mtp-path-index"` — hash-table: absolute-path → object-id
- `"mtp-root-objects"` — list of object-ids at storage root

## Testing

- Framework: ERT (built-in) with `cl-letf` for mocking `call-process`
- Fixture data in `test/fixtures/` captured from real device sessions (mtp-detect and mtp-files output)
- Integration tests use a throwaway named Emacs daemon driven by `emacsclient -e`

## System Dependencies

Requires `libmtp` system package: `brew install libmtp`

Emacs: 28.1+ (for built-in `transient`), currently running 30.2 via `emacs-plus@30` with dynamic modules enabled.

## Research Documents

Detailed research in `docs/research/`:
- `mtp-protocol-research.md` — MTP protocol, libmtp API, CLI tools, Emacs interfacing approaches
- `tramp-integration-research.md` — Tramp internals, tramp-adb.el analysis, handler alist patterns
- `package-design.md` — Full API design, user stories, configuration, transient menu layout

Specifications: `docs/REQUIREMENTS.md` and `docs/SPEC.md` (includes full task breakdown, Makefile, CI config, and file tree).

## Elisp Conventions

- Do not add comments to code
- Minimum Emacs version: 28.1
- Package header: `(emacs "28.1")`
- Customization group: `mtp` under `files` and `tramp`
- All defcustom variables prefixed `mtp-`
- CLI output parsing uses `rx`-based structured regexps
- No external Elisp dependencies
- Supernote default bookmarks: Document/, Note/, EXPORT/, INBOX/, MyStyle/, SCREENSHOT/
