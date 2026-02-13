## Context

MTP protocol creates new objects on upload rather than overwriting existing ones. The current implementation of `write-region` and `copy-file` in mtp-tramp.el uploads new content without removing existing files at the same path, causing duplicate filenames on the device. The path-index cache tracks files by path, but after upload and cache rebuild, only one object (likely the newest) is accessible via path lookup.

Backend already has `mtp-backend-delete-file` which now requires the `-n` flag (fixed in prior change). Cache architecture stores both object-tree (id → object plist) and path-index (path → id) as connection properties.

## Goals / Non-Goals

**Goals:**
- Prevent duplicate files on device when saving buffers or copying files to existing paths
- Maintain transactional semantics: delete old, upload new, rebuild cache
- Preserve existing error handling for file-already-exists when `ok-if-already-exists` is nil

**Non-Goals:**
- Atomic rename operation (MTP doesn't support MoveObject reliably)
- Optimistic locking or conflict detection (single-user workflow assumption)
- Handling stale cache scenarios (existing cache invalidation after write is sufficient)

## Decisions

### Decision 1: Check-then-delete before upload (not after)
Delete the existing object BEFORE calling `mtp-backend-send-file`, not during cache rebuild.

Rationale: Ensures deterministic behavior. If upload fails after delete, cache rebuild will reflect the deletion (object is gone). If we deleted during rebuild, we'd have two objects on the device until rebuild.

Alternative considered: Delete during cache rebuild by detecting duplicates. Rejected because it makes the upload side effect (deletion) invisible until rebuild, violating least-surprise.

### Decision 2: Use normalized path for existence check
Use `(mtp-tramp--normalize-path localname)` as the path-index key.

Rationale: Consistent with existing cache key structure. The normalize function strips trailing slashes and ensures canonical form.

Alternative considered: Direct localname lookup. Rejected because path-index uses normalized keys throughout.

### Decision 3: Require `-n` flag for delete
Call `(mtp-backend-delete-file (symbol-value 'mtp-delfile-program) existing-id)` with the variable holding the program path that includes `-n`.

Rationale: Backend function was fixed to require `-n` in prior change. The program variable now holds the correct path.

Alternative considered: Passing `"-n"` as explicit arg. Rejected because backend interface expects program path only (args baked into program path via customization).

## Risks / Trade-offs

**Risk**: Delete succeeds but upload fails → file is lost.
- **Mitigation**: Existing cache rebuild will reflect true state. User can re-copy from local source. No worse than manual delete + copy workflow.

**Risk**: Path exists in cache but object was deleted externally → `mtp-backend-delete-file` fails.
- **Mitigation**: Backend delete failure signals `file-error`, propagated to user. Cache rebuild will correct the stale entry.

**Trade-off**: Extra delete operation adds latency to every overwrite.
- **Accepted**: Correctness over performance. MTP is already slow; one extra command is negligible vs. user confusion from duplicates.
