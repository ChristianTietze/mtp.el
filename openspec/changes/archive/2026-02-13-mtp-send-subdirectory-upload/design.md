## Context

The current implementation relies on `mtp-sendfile` from libmtp, which hardcodes `parent_id=0`, forcing all uploads to the device root. This breaks write-region, copy-file, and rename-file operations targeting subdirectories. The `mtp-backend-send-file` function already passes the correct arguments (local-path, parent-id, storage-id) but the underlying CLI tool ignores the parent-id and storage-id parameters.

## Goals / Non-Goals

**Goals:**
- Enable file uploads to any directory on the MTP device by respecting parent_id and storage_id
- Maintain backward compatibility with existing Elisp API
- Provide a minimal, maintainable C wrapper around libmtp

**Non-Goals:**
- Supporting batch uploads or advanced MTP features beyond single-file send
- Cross-platform C code (macOS-focused, Homebrew libmtp installation assumed)
- Rewriting existing Elisp error handling or cache invalidation logic

## Decisions

### Decision 1: Write a C helper instead of using stock mtp-sendfile

**Rationale**: The stock `mtp-sendfile` from libmtp hardcodes parent_id=0. Wrapping `LIBMTP_Send_File_From_File()` in a minimal C tool is the most direct solution.

**Alternatives considered**:
- **FUSE via simple-mtpfs**: Would require mounting the device, adds complexity, and relies on third-party tool stability
- **Patch libmtp upstream**: Too slow for immediate fix, and the tool is feature-complete for its use case (root uploads)
- **Pure Elisp libmtp FFI**: Emacs dynamic module support is complex and overkill for a single function call

**Trade-off**: Introduces a C compilation step, but isolates complexity to a single ~100 LOC file.

### Decision 2: Use LIBMTP_Send_File_From_File() instead of file descriptor version

**Rationale**: Simpler API that accepts a file path directly. We don't need streaming or chunked uploads.

**Alternatives considered**:
- **LIBMTP_Send_File_From_File_Descriptor()**: More flexible but requires manual file descriptor management with no benefit for our use case

### Decision 3: Accept arguments as <local-file> <parent-id> <storage-id>

**Rationale**: This matches the existing `mtp-backend-send-file` call site. No Elisp changes needed beyond updating the program name.

**Alternatives considered**:
- **Named flags (--parent-id, --storage-id)**: More verbose, no benefit for a 3-argument tool

### Decision 4: Compile with pkg-config --cflags --libs libmtp

**Rationale**: Standard approach for linking against system libraries. Works with Homebrew-installed libmtp.

**Alternatives considered**:
- **Hardcoded paths**: Brittle across libmtp versions and Homebrew updates

## Risks / Trade-offs

**[Risk]** C compilation failure on systems without libmtp dev headers → **Mitigation**: Document `brew install libmtp` as prerequisite; Makefile target fails fast with clear error

**[Risk]** libmtp API changes breaking compatibility → **Mitigation**: Pin to stable 1.1.x API (current: 1.1.22); API has been stable for years

**[Risk]** Tool only opens first MTP device → **Mitigation**: Document limitation; matches existing mtp-detect behavior; multi-device support deferred to future work

**[Trade-off]** C code requires separate compilation step vs pure Elisp → Acceptable for fixing critical functionality blocker

**[Trade-off]** Error messages from C tool vs Elisp-native errors → C tool writes to stderr, Elisp captures and re-signals as file-error (existing pattern)

## Migration Plan

1. Write `tools/mtp-send.c` with libmtp API calls
2. Add `tools` Makefile target that compiles with `pkg-config`
3. Update `mtp-sendfile-program` defcustom default from `"mtp-sendfile"` to `"mtp-send"`
4. Verify `mtp-backend-send-file` arg order (already correct: local-path parent-id storage-id)
5. Run `make all` to confirm Elisp tests pass
6. Run `make tools` to compile C helper
7. Manual integration test: write-region to subdirectory on real device

Rollback: Revert defcustom to `"mtp-sendfile"` (functionality broken either way, but code compiles)

## Open Questions

None - implementation is straightforward libmtp API wrapping.
