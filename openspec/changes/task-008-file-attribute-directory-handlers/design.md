## Context

TASK-005 registered the Tramp handler alist with six cache-reading handlers stubbed as `ignore`. TASK-006a/b built the object-tree and path-index hash tables, and TASK-007 implemented `mtp-tramp-maybe-open-connection` which populates these as Tramp connection properties. The handlers now need to read from these connection properties to serve real file metadata.

The reference implementation is `tramp-adb.el`, which shells out to `ls` on the device. Our approach is simpler: all data is already in memory (the object-tree cache), so every handler is a hash-table lookup with no subprocess calls.

## Goals / Non-Goals

**Goals:**
- All six handlers return correct data from the in-memory cache
- `file-attributes` returns the 11-element list format that Tramp and Emacs expect
- `directory-files-and-attributes` includes "." and ".." entries and supports MATCH/NOSORT
- Dired can render MTP directories via the default `tramp-handle-insert-directory`

**Non-Goals:**
- No custom `insert-directory` handler (default delegates to `ls-lisp` which calls our handlers)
- No ID-FORMAT handling for numeric UIDs (MTP always uses synthetic "mtp"/"mtp")
- No write-path handlers (TASK-009+)
- No cache invalidation (read-only handlers)

## Decisions

### 1. Connection property access pattern

Each handler calls `mtp-tramp-maybe-open-connection` first (ensures cache is populated), then reads `"mtp-object-tree"` and `"mtp-path-index"` from connection properties via `tramp-get-connection-property`.

**Rationale**: Follows the same pattern as `tramp-adb.el` where handlers call the connection-open function before accessing data. Ensures the cache is always warm.

**Alternative considered**: Pass hash tables as arguments. Rejected because Tramp's handler dispatch provides only the standard Emacs function signature (e.g., `file-attributes FILENAME &optional ID-FORMAT`).

### 2. file-attributes returns synthetic Unix metadata

The 11-element list uses:
- TYPE: `t` for directory, `nil` for file (no symlinks on MTP)
- LINKS: always 1
- UID/GID: `"mtp"` / `"mtp"` (string form, per id-format default)
- ATIME/MTIME/CTIME: all set to object `:mtime` (MTP has only mtime); when `:mtime` is 0, use `tramp-time-dont-know`
- SIZE: from object `:size`; 0 for directories
- MODE: `"-rw-r--r--"` for files, `"drwxr-xr-x"` for directories
- INODE: object `:id` (unique within session)
- DEVICE: 0

**Rationale**: Matches SPEC Section 5.10 exactly. Using `tramp-time-dont-know` for zero mtime prevents Emacs from displaying misleading timestamps.

### 3. directory-files-and-attributes builds "." and ".." from parent

"." entry gets the directory's own attributes. ".." entry gets the parent directory's attributes (looked up via the directory's parent-id), or the same as "." for root. MATCH regexp is applied to entry names. Without NOSORT, entries are sorted alphabetically by name.

**Rationale**: Emacs and Dired expect "." and ".." in directory listings. `tramp-handle-directory-files` delegates to `directory-files-and-attributes` and strips attributes, so this handler must produce the complete listing.

**Alternative considered**: Using `tramp-skeleton-directory-files-and-attributes` macro (Emacs 29+). Rejected per project constraint requiring Emacs 28.1 compatibility.

### 4. Root path "/" treated as synthetic directory

The root path "/" has no object in the MTP object tree (MTP root is a virtual container, not an object). `file-exists-p` returns t for "/". `file-attributes` returns a synthetic directory entry with mtime 0 and inode 0.

**Rationale**: Tramp paths like `/mtp::/` must resolve to a valid directory for Dired and `expand-file-name` to work.

### 5. Path normalization

Handlers strip trailing slashes from localname before lookup (except bare "/"). Paths in the path-index never have trailing slashes (they're built from object names).

**Rationale**: Tramp may pass either `/Document` or `/Document/` depending on context. The path-index stores `/Document` only.

## Risks / Trade-offs

- [All times are mtime] The MTP protocol only provides modification time. All three time fields (atime, mtime, ctime) are set to the same value. This is cosmetic and matches what `tramp-adb.el` does for ctime. -> No mitigation needed; standard Tramp practice.
- [Root "/" is synthetic] If any code checks `(file-attributes "/mtp::/")` expecting a real MTP object, it will get synthetic data with inode 0. -> Mitigation: Document that inode 0 means "virtual root"; all real objects have non-zero ids.
- [COUNT parameter in directory-files-and-attributes] Emacs 29+ adds a COUNT parameter. Our handler accepts it for signature compatibility but ignores it in the MVP. -> Mitigation: Accept the parameter, apply it if non-nil by truncating the result list.
