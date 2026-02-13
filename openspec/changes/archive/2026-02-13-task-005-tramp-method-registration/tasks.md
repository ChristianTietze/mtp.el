## 1. Method Constant and GVFS Detection

- [ ] 1.1 Define `mtp-tramp-method` defconst that checks `(bound-and-true-p tramp-gvfs-enabled)` and sets `"mtp"` or `"mtpfs"` accordingly; emit `display-warning` at level `:warning` in group `mtp` when falling back to `"mtpfs"`

## 2. Tramp Method Registration

- [ ] 2.1 Add `tramp--with-startup` block that registers the method in `tramp-methods` with a minimal entry (no login program, no tmpdir, no port)
- [ ] 2.2 Add default empty host to `tramp-default-host-alist` for `mtp-tramp-method` inside the same startup block
- [ ] 2.3 Define placeholder `mtp-tramp-completion-function` that returns nil, and register it via `tramp-set-completion-function` inside the startup block

## 3. Handler Alist

- [ ] 3.1 Define `mtp-tramp-file-name-handler-alist` as a `defconst` with all ~66 entries: 15 custom `mtp-tramp-handle-*` stubs, ~33 `tramp-handle-*` defaults, ~18 `ignore` entries, following the exact operation lists from SPEC.md Section 5.9
- [ ] 3.2 Define the 15 custom handler functions (`mtp-tramp-handle-copy-file`, `mtp-tramp-handle-delete-directory`, etc.) as stubs using `ignore` — each declared with the correct argument signature as a `defun` that returns nil

## 4. Predicate and Dispatch

- [ ] 4.1 Define `mtp-tramp-file-name-p` as `defsubst` using `tramp-ensure-dissected-file-name` and `tramp-file-name-method` to match against `mtp-tramp-method`
- [ ] 4.2 Define `mtp-tramp-file-name-handler` dispatch function that looks up operation in the handler alist, calls via `save-match-data` if found, delegates to `tramp-run-real-handler` otherwise
- [ ] 4.3 Add second `tramp--with-startup` block calling `tramp-register-foreign-file-name-handler` with the predicate and handler

## 5. Tests

- [ ] 5.1 Add ERT test `mtp-test-tramp-method-registered` verifying `mtp-tramp-method` appears in `tramp-methods` after `(require 'mtp-tramp)`
- [ ] 5.2 Add ERT test `mtp-test-tramp-dissect-file-name` verifying `(tramp-dissect-file-name "/mtp::/")` returns a valid vector with empty host
- [ ] 5.3 Add ERT test `mtp-test-tramp-file-name-predicate` verifying the predicate matches `/mtp::/` and `/mtp:Supernote_A5_X:/Document/` and rejects `/ssh:host:/path`
- [ ] 5.4 Add ERT test `mtp-test-tramp-handler-alist-completeness` verifying the handler alist has at least 55 entries and contains all expected custom, default, and ignore operations

## 6. Validation

- [ ] 6.1 Run `make all` (compile + lint + test) and verify all three pass with zero warnings
