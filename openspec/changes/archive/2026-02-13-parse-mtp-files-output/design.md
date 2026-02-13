## Context

`mtp-backend.el` already implements `mtp-backend-detect` which parses `mtp-detect` CLI output into device plists. The same pattern needs to be applied for `mtp-files` output, which produces a flat listing of every file and directory on an MTP device. This listing is the sole data source for building the object tree cache that all downstream Tramp file operations depend on.

The `mtp-files` output format uses blank-line-separated blocks with indented field lines: `File ID:`, `Filename:`, `File size N (... KB) bytes`, `Parent ID:`, `Storage ID:`, `Filetype:`. Notably, modification dates are absent from the output (DA-07).

The existing codebase establishes patterns: `rx`-based regexp parsing, `cl-letf` mocking of `call-process` in tests, fixture files captured from real device sessions.

## Goals / Non-Goals

**Goals:**

- Parse `mtp-files` output into a flat list of object plists matching the MTP Object entity shape from SPEC.md Section 4.1
- Handle all field variations: `Filetype: FOLDER` vs other types, zero-byte files, filenames with spaces
- Return empty list for devices with no files
- Signal `file-error` on non-zero exit code from `mtp-files`
- Follow established parsing patterns from `mtp-backend-detect`

**Non-Goals:**

- Building the object tree or path index (TASK-006a)
- Per-directory listing (not supported by `mtp-files` CLI)
- Parsing `mtp-folders` output (DA-01 confirms `mtp-files` Parent ID is sufficient)
- Handling multiple devices in a single call (CLI auto-detects single device)
- Parsing modification time from output (DA-07: field is absent)

## Decisions

**D1: Split-then-parse approach (same as mtp-detect parser)**

Split output on blank lines into per-object blocks, then parse each block independently with `rx` regexps. This isolates parsing failures to individual objects and matches the established pattern in `mtp--split-detect-blocks` / `mtp--parse-detect-device`.

Alternative: Line-by-line state machine. Rejected because the block-based approach is already proven in the codebase and produces cleaner code.

**D2: Use `with-temp-buffer` and `re-search-forward` for field extraction**

Same approach as `mtp--parse-detect-device`: insert block text into a temp buffer, use `rx`-based regexps with `re-search-forward` to extract each field. This is idiomatic Emacs Lisp and handles field ordering variation gracefully.

**D3: Map `Filetype: FOLDER` to `:type dir`, everything else to `:type file`**

The SPEC defines only two type values. `mtp-files` output shows various Filetype values (`unknown`, `FOLDER`, etc.). Only `FOLDER` indicates a directory; all others are files.

**D4: Use 0 as `:mtime` placeholder**

DA-07 documents that modification dates may be absent from `mtp-files` output. Using 0 (Unix epoch) as the placeholder value produces a valid Emacs time value and is consistent with Tramp conventions for unknown timestamps. Downstream `file-attributes` will convert this to `(0 0)` Emacs time format.

**D5: Parse `File size` with regexp capturing the raw byte count**

The format is `File size N (M KB) bytes`. Extract N (the byte count before the parenthesized human-readable form). Use `string-to-number` for conversion.

## Risks / Trade-offs

**[Risk] Output format varies across libmtp versions** -- Mitigated by using flexible field-matching regexps that tolerate whitespace variations. Fixture data captured from real device ensures baseline correctness.

**[Risk] Very large file listings (10,000+ objects) could be slow to parse** -- Acceptable per DA-04 (typical devices have < 2,000 files). The bridge backend (Phase 2) addresses this for larger devices.

**[Risk] Filenames containing newlines or unusual characters** -- MTP filenames on real devices (especially Supernote) use conventional names. The parser handles any single-line filename; multi-line filenames would require block-splitting changes.
