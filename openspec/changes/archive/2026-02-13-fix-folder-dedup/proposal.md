## Why

Both `mtp-files` and `mtp-folders` list directories, causing duplicate object IDs in the cache. The current implementation uses `(append folders files)` and relies on last-writer-wins behavior in `mtp-tramp-build-object-tree`, which coincidentally works for most cases but is fragile. If `mtp-folders` has IDs not in `mtp-files` (empty folders), those retain incorrect metadata (storage-id=0, potentially wrong type). This can cause path lookup failures and incorrect file type detection.

## What Changes

- Add defensive merge logic in `mtp-tramp-build-object-tree` to preserve `:type 'dir` when overwriting directory entries
- Document the `(append folders files)` ordering contract in `mtp-tramp-maybe-open-connection` and `mtp-tramp--refresh-cache`
- Add tests verifying merge behavior when duplicate IDs have conflicting type metadata

## Capabilities

### New Capabilities

- `object-tree-merge`: Defensive merge behavior when building object tree from duplicate entries

### Modified Capabilities

## Impact

- `mtp-tramp.el`: `mtp-tramp-build-object-tree` function gains merge logic
- `mtp-tramp.el`: `mtp-tramp-maybe-open-connection` and `mtp-tramp--refresh-cache` gain ordering documentation
- `test/mtp-test.el`: New tests for duplicate ID merge scenarios
