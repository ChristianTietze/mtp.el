## ADDED Requirements

### Requirement: MTP method constant determined by GVFS state
The package SHALL define a constant `mtp-tramp-method` that holds the Tramp method name string. When `tramp-gvfs-enabled` is nil or unbound, the method name SHALL be `"mtp"`. When `tramp-gvfs-enabled` is non-nil, the method name SHALL be `"mtpfs"` and the package SHALL emit a warning via `display-warning` with level `:warning` in the `mtp` warning group indicating the fallback.

#### Scenario: GVFS not active
- **WHEN** `tramp-gvfs-enabled` is nil or unbound at registration time
- **THEN** `mtp-tramp-method` equals `"mtp"`

#### Scenario: GVFS active
- **WHEN** `tramp-gvfs-enabled` is non-nil at registration time
- **THEN** `mtp-tramp-method` equals `"mtpfs"` and a warning is emitted via `display-warning`

### Requirement: Tramp method registered in tramp-methods
The package SHALL register the MTP method in `tramp-methods` using `tramp--with-startup` for deferred initialization. The method entry SHALL use `mtp-tramp-method` as its name. The entry requires no login program, tmpdir, or default port since MTP does not use shell sessions.

#### Scenario: Method appears after require
- **WHEN** `(require 'mtp)` completes
- **THEN** `mtp-tramp-method` appears as a key in `tramp-methods`

#### Scenario: Method entry is minimal
- **WHEN** the method is looked up in `tramp-methods`
- **THEN** the entry contains no `tramp-login-program` property

### Requirement: Default empty host registered
The package SHALL add an entry to `tramp-default-host-alist` for the MTP method with nil user and empty string `""` as the default host. This enables the `/mtp::/` shorthand for single-device auto-detection.

#### Scenario: Empty host file name is valid
- **WHEN** `(tramp-dissect-file-name "/mtp::/")` is called
- **THEN** it returns a valid tramp-file-name vector with empty string host

### Requirement: Completion function registered
The package SHALL register a completion function for the MTP method via `tramp-set-completion-function`. The initial completion function `mtp-tramp-completion-function` SHALL return nil (no completions) as a placeholder for future device-based completion.

#### Scenario: Completion function is set
- **WHEN** the method is registered
- **THEN** `tramp-get-completion-function` for the method returns a list containing the completion function

### Requirement: File name predicate identifies MTP paths
The package SHALL define `mtp-tramp-file-name-p` as a `defsubst` that accepts a vec-or-filename argument and returns non-nil when the Tramp method matches `mtp-tramp-method`. The predicate SHALL use `tramp-ensure-dissected-file-name` to handle both string and vector inputs.

#### Scenario: Predicate matches MTP path string
- **WHEN** `mtp-tramp-file-name-p` is called with `"/mtp::/"`
- **THEN** it returns non-nil

#### Scenario: Predicate matches MTP path with device
- **WHEN** `mtp-tramp-file-name-p` is called with `"/mtp:Supernote_A5_X:/Document/"`
- **THEN** it returns non-nil

#### Scenario: Predicate rejects non-MTP path
- **WHEN** `mtp-tramp-file-name-p` is called with `"/ssh:host:/path"`
- **THEN** it returns nil

### Requirement: Handler dispatch function routes operations
The package SHALL define `mtp-tramp-file-name-handler` that looks up the operation in `mtp-tramp-file-name-handler-alist`. If found, it SHALL call the mapped handler with `save-match-data`. If not found, it SHALL delegate to `tramp-run-real-handler`.

#### Scenario: Known operation dispatches to handler
- **WHEN** an operation listed in the handler alist is invoked on an MTP path
- **THEN** the corresponding handler function from the alist is called

#### Scenario: Unknown operation falls through
- **WHEN** an operation not in the handler alist is invoked on an MTP path
- **THEN** `tramp-run-real-handler` is called for that operation

### Requirement: Foreign file name handler registered
The package SHALL register the predicate and handler via `tramp-register-foreign-file-name-handler` inside a `tramp--with-startup` block, following the `tramp-adb.el` pattern.

#### Scenario: Handler is registered
- **WHEN** Tramp startup completes
- **THEN** `mtp-tramp-file-name-p` and `mtp-tramp-file-name-handler` are registered as a foreign file name handler pair

### Requirement: Full handler alist with all operations
The package SHALL define `mtp-tramp-file-name-handler-alist` as a `defconst` containing entries for all file operations. The alist SHALL map:

Custom MTP handlers (stubbed as `ignore` initially): `copy-file`, `delete-directory`, `delete-file`, `directory-files-and-attributes`, `file-attributes`, `file-executable-p`, `file-exists-p`, `file-local-copy`, `file-name-all-completions`, `file-readable-p`, `file-system-info`, `file-writable-p`, `make-directory`, `rename-file`, `write-region`.

Tramp default handlers (`tramp-handle-*`): `access-file`, `add-name-to-file`, `copy-directory`, `directory-file-name`, `directory-files`, `dired-uncache`, `expand-file-name`, `file-accessible-directory-p`, `file-directory-p`, `file-equal-p`, `file-in-directory-p`, `file-local-name`, `file-modes`, `file-name-as-directory`, `file-name-completion`, `file-name-directory`, `file-name-nondirectory`, `file-newer-than-file-p`, `file-regular-p`, `file-remote-p`, `file-symlink-p`, `file-truename`, `find-backup-file-name`, `insert-directory`, `insert-file-contents`, `load`, `make-auto-save-file-name`, `make-nearby-temp-file`, `set-visited-file-modtime`, `substitute-in-file-name`, `temporary-file-directory`, `unhandled-file-name-directory`, `verify-visited-file-modtime`.

Ignored operations (`ignore`): `dired-compress-file`, `exec-path`, `file-acl`, `file-notify-add-watch`, `file-notify-rm-watch`, `file-notify-valid-p`, `file-ownership-preserved-p`, `file-selinux-context`, `make-process`, `make-symbolic-link`, `process-file`, `set-file-acl`, `set-file-modes`, `set-file-selinux-context`, `set-file-times`, `shell-command`, `start-file-process`, `vc-registered`.

#### Scenario: All custom operations are mapped
- **WHEN** the handler alist is examined
- **THEN** all 15 custom operations have entries mapping to `mtp-tramp-handle-*` functions

#### Scenario: All default operations are mapped
- **WHEN** the handler alist is examined
- **THEN** all 33 default operations have entries mapping to `tramp-handle-*` functions

#### Scenario: All ignored operations are mapped
- **WHEN** the handler alist is examined
- **THEN** all 18 ignored operations have entries mapping to `ignore`

#### Scenario: Alist is exhaustive
- **WHEN** the total number of entries in the alist is counted
- **THEN** there are at least 55 entries covering all Tramp file operations
