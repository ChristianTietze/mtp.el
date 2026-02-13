## Context

Both `mtp-files` and `mtp-folders` backend commands return directory objects with the same IDs. The cache building code in `mtp-tramp-build-object-tree` does `(puthash id obj tree)` for each object, so later entries overwrite earlier ones. Currently `(append folders files)` ensures files come second, which works for most cases because `mtp-files` has correct metadata (storage-id, size, filetype). However, empty directories may only appear in `mtp-folders`, and those entries have hardcoded metadata (storage-id=0, type always 'dir from parsing) that isn't always corrected by the storage-id fixup pass.

The storage-id fixup pass (added in `fix-folders-storage-id`) already handles storage-id=0 values by propagating from parent. This change addresses the remaining fragility: preserving correct `:type` when duplicate IDs are merged.

## Goals / Non-Goals

**Goals:**
- Preserve `:type 'dir` when a directory object is overwritten by a duplicate ID
- Document the ordering contract for `(append folders files)`
- Add test coverage for duplicate ID merge scenarios
- Maintain zero runtime overhead for the common path (no duplicates)

**Non-Goals:**
- Changing the `(append folders files)` order or deduplication strategy
- Deep merge of all fields (only type needs defensive handling)
- Validating consistency of other fields between duplicates

## Decisions

**Decision: Defensive merge in `mtp-tramp-build-object-tree` rather than deduplication before append**

Check for existing entry on each `puthash`. If found and existing `:type` is `'dir`, preserve it in the new entry before overwriting.

Rationale: Simple, localized change. Deduplication would require stable ID ordering assumptions and more complex logic. The merge approach makes the existing behavior explicit and defensive.

Alternatives considered:
- Deduplicate before append: Would require tracking which source (folders vs files) each ID came from, more complex
- Always prefer mtp-files entries: Fails for empty directories that only appear in mtp-folders
- Full deep merge: Over-engineering, only type needs protection

**Decision: Document ordering contract in comments where append happens**

Add comments in `mtp-tramp-maybe-open-connection` and `mtp-tramp--refresh-cache` explaining why `(append folders files)` order matters and what the merge behavior is.

Rationale: Makes the implicit contract explicit for future maintainers.

## Risks / Trade-offs

**Risk: Hash table lookup on every insert adds overhead**
→ Mitigation: `gethash` is O(1) and fast in practice. Only happens during cache build (infrequent operation).

**Risk: Type preservation logic may mask upstream bugs in backend parsing**
→ Mitigation: Tests verify correct behavior. If backend incorrectly reports a file as directory, this merge won't make it worse (mtp-files would have already set type correctly).

**Trade-off: Still relies on append ordering for other fields**
→ Accepted: Full deep merge is overkill. Storage-id is already handled by fixup pass. Other fields (size, mtime) are inherently correct from mtp-files source.
