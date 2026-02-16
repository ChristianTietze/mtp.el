# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

mtp.el is an Emacs Lisp package providing MTP (Media Transfer Protocol) device access from Emacs, primarily targeting macOS where Tramp's built-in GVFS-based MTP support is unavailable. The primary use case is file management on Supernote e-ink tablets via USB.

## Architecture

Four-layer design:

- **lisp/mtp.el** — Public API: interactive commands (`mtp-browse`, `mtp-list-devices`, `mtp-jump`, `mtp-menu`), customization group, device discovery, transient menu
- **lisp/mtp-tramp.el** — Tramp integration: registers `"mtp"` method (when GVFS is not active), implements file operation handler alist following `tramp-adb.el` patterns. File name syntax: `/mtp:DEVICE:/path/on/device`
- **lisp/mtp-backend.el** — Backend dispatch layer with dual backend support: dispatches operations to either the dynamic module or CLI tools based on `mtp-backend-type` (auto-detected at load time). CLI backend uses `libmtp` tools (`mtp-detect`, `mtp-getfile`, `mtp-sendfile`, `mtp-delfile`, `mtp-newfolder`)
- **lisp/mtp-module.el** / **lisp/mtp-module.c** — Optional dynamic module: C code linking directly to `libmtp` for better performance, with an Elisp loader shim. Falls back gracefully to CLI when not compiled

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
make vm-quickstart  # bootstrap Linux VM with USB passthrough + attach
make vm-ssh         # reconnect to VM tmux session
make vm-start-mtp   # headless start with virtual MTP device (no real USB needed)
make vm-stop        # stop QEMU
make vm-doctor      # diagnostics: cloud-init, tools, Emacs daemon
make vm-eval EXPR='…' # eval Elisp in VM daemon
make vm-logs-tail   # stream VM messages.log
make vm-logs-copy   # copy VM logs to .vm/debian/logs/latest/
make test-visual    # visual tests with tmux screen capture
make interactive    # start Emacs daemon with debug logging
```

Local CI:

```sh
.forgejo/local-ci.sh 30.2-ci  # run compile+lint+test in Docker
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

- **Flat multi-storage namespace**: Both backends merge all storages into a single directory tree (storage_id=0 for reads, parent object's storage-id for writes). This works but can theoretically have name collisions if two storages have identically-named root directories. Other tools (GVFS, Windows Explorer, Android File Transfer) show separate virtual directories per storage ("Internal Storage/", "SD Card/") instead. See IMPROVEMENTS.md for future virtual-directory approach.

## C Module Error Handling

C dynamic modules cannot safely throw Elisp errors for all failure modes. Use a two-layer defense:

- **Elisp layer** (lisp/mtp-backend.el): validate all inputs before calling C, signal `error` with a descriptive message. This is the user-facing boundary.
- **C layer** (lisp/mtp-module.c): `assert()` the same preconditions as crash-on-bug guards for programming errors that should never be reachable from user input.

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
- `dev/vm/` contains QEMU VM scripts for USB passthrough testing on any platform. `make vm-quickstart` downloads a Debian cloud image, provisions Emacs + libmtp, passes through the USB device, syncs the repo, and starts a tmux session
- Integration tests (`test/test-integ.sh`) and visual tests (`test/test-visual.sh`) run inside the VM with a real MTP device
- VM state persists in `.vm/debian/` (disk image, SSH keys, logs)

## System Dependencies

Requires `libmtp` >= 1.1.0: `brew install libmtp`. The build pins this minimum via `pkg-config --atleast-version`. All `LIBMTP_file_t` deallocation uses `LIBMTP_destroy_file_t()` (available since 0.0.3) rather than manual free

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
