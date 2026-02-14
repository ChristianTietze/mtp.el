## ADDED Requirements

### Requirement: Forced CLI backend dispatch for file-attributes handler
A test with `(let ((mtp-backend-type 'cli)) ...)` SHALL call `mtp-tramp-handle-file-attributes` and verify the handler uses the CLI path (object-tree / path-index lookup) rather than the module path (`mtp-backend-resolve-path`).

#### Scenario: file-attributes via forced CLI
- **WHEN** `mtp-backend-type` is dynamically bound to `cli` and `mtp-tramp-handle-file-attributes` is called for `/mtp::/Document/file.txt`
- **THEN** the handler reads from the path-index and object-tree connection properties and does NOT call `mtp-backend-resolve-path`

### Requirement: Forced module backend dispatch for file-attributes handler
A test with `(let ((mtp-backend-type 'module)) ...)` SHALL call `mtp-tramp-handle-file-attributes` and verify the handler uses the module path (`mtp-backend-resolve-path` and `mtp-backend-list-dir`).

#### Scenario: file-attributes via forced module
- **WHEN** `mtp-backend-type` is dynamically bound to `module` and `mtp-tramp-handle-file-attributes` is called for `/mtp::/Document/file.txt`
- **THEN** the handler calls `mtp-backend-resolve-path` and `mtp-backend-list-dir` and does NOT read from path-index

### Requirement: Forced CLI backend dispatch for file-exists-p handler
A test SHALL verify `mtp-tramp-handle-file-exists-p` uses path-index lookup when `mtp-backend-type` is `cli`.

#### Scenario: file-exists-p via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-file-exists-p` is called for an existing file
- **THEN** the handler checks the path-index hash table and does NOT call `mtp-backend-resolve-path`

### Requirement: Forced module backend dispatch for file-exists-p handler
A test SHALL verify `mtp-tramp-handle-file-exists-p` uses `mtp-backend-resolve-path` when `mtp-backend-type` is `module`.

#### Scenario: file-exists-p via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-file-exists-p` is called for an existing file
- **THEN** the handler calls `mtp-backend-resolve-path` and does NOT check path-index

### Requirement: Forced CLI backend dispatch for directory-files-and-attributes handler
A test SHALL verify `mtp-tramp-handle-directory-files-and-attributes` uses object-tree children lookup when `mtp-backend-type` is `cli`.

#### Scenario: directory-files-and-attributes via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-directory-files-and-attributes` is called for `/mtp::/Document`
- **THEN** the handler reads from root-objects or object-tree to find children and does NOT call `mtp-backend-list-dir`

### Requirement: Forced module backend dispatch for directory-files-and-attributes handler
A test SHALL verify `mtp-tramp-handle-directory-files-and-attributes` uses `mtp-backend-list-dir` when `mtp-backend-type` is `module`.

#### Scenario: directory-files-and-attributes via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-directory-files-and-attributes` is called for `/mtp::/Document`
- **THEN** the handler calls `mtp-backend-list-dir` to enumerate children

### Requirement: Forced CLI backend dispatch for file-name-all-completions handler
A test SHALL verify `mtp-tramp-handle-file-name-all-completions` uses object-tree children lookup when `mtp-backend-type` is `cli`.

#### Scenario: file-name-all-completions via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-file-name-all-completions` is called
- **THEN** the handler uses root-objects or object-tree and does NOT call `mtp-backend-list-dir`

### Requirement: Forced module backend dispatch for file-name-all-completions handler
A test SHALL verify `mtp-tramp-handle-file-name-all-completions` uses `mtp-backend-list-dir` when `mtp-backend-type` is `module`.

#### Scenario: file-name-all-completions via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-file-name-all-completions` is called
- **THEN** the handler calls `mtp-backend-list-dir` to enumerate children

### Requirement: Forced CLI backend dispatch for file-local-copy handler
A test SHALL verify `mtp-tramp-handle-file-local-copy` uses path-index and `mtp-backend-get-file` with the CLI program argument when `mtp-backend-type` is `cli`.

#### Scenario: file-local-copy via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-file-local-copy` is called
- **THEN** the handler resolves via path-index and calls `mtp-backend-get-file` with the `mtp-getfile-program` symbol value as the first argument

### Requirement: Forced module backend dispatch for file-local-copy handler
A test SHALL verify `mtp-tramp-handle-file-local-copy` uses `mtp-backend-resolve-path` and calls `mtp-backend-get-file` with object-id and vec when `mtp-backend-type` is `module`.

#### Scenario: file-local-copy via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-file-local-copy` is called
- **THEN** the handler resolves via `mtp-backend-resolve-path` and calls `mtp-backend-get-file` with the object-id and the Tramp connection vector

### Requirement: Forced CLI backend dispatch for write-region handler
A test SHALL verify `mtp-tramp-handle-write-region` uses path-index for destination resolution and calls `mtp-backend-send-file` with the CLI program argument when `mtp-backend-type` is `cli`.

#### Scenario: write-region via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-write-region` is called
- **THEN** the handler resolves parent directory via path-index, uses device plist for storage-id, and calls `mtp-backend-send-file` with `mtp-sendfile-program`

### Requirement: Forced module backend dispatch for write-region handler
A test SHALL verify `mtp-tramp-handle-write-region` uses `mtp-backend-resolve-path` and calls `mtp-backend-send-file` with vec when `mtp-backend-type` is `module`.

#### Scenario: write-region via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-write-region` is called
- **THEN** the handler resolves parent via `mtp-backend-resolve-path`, uses `mtp-storage-id` connection property, and calls `mtp-backend-send-file` with the Tramp connection vector

### Requirement: Forced CLI backend dispatch for delete-file handler
A test SHALL verify `mtp-tramp-handle-delete-file` uses path-index and calls `mtp-backend-delete-file` with the CLI program argument when `mtp-backend-type` is `cli`.

#### Scenario: delete-file via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-delete-file` is called
- **THEN** the handler resolves via path-index and calls `mtp-backend-delete-file` with `mtp-delfile-program`

### Requirement: Forced module backend dispatch for delete-file handler
A test SHALL verify `mtp-tramp-handle-delete-file` uses `mtp-backend-resolve-path` and calls `mtp-backend-delete-file` with vec when `mtp-backend-type` is `module`.

#### Scenario: delete-file via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-delete-file` is called
- **THEN** the handler resolves via `mtp-backend-resolve-path` and calls `mtp-backend-delete-file` with the Tramp connection vector

### Requirement: Forced CLI backend dispatch for delete-directory handler
A test SHALL verify `mtp-tramp-handle-delete-directory` uses path-index and calls `mtp-backend-delete-file` with the CLI program argument when `mtp-backend-type` is `cli`.

#### Scenario: delete-directory via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-delete-directory` is called on an empty directory
- **THEN** the handler resolves via path-index and calls `mtp-backend-delete-file` with `mtp-delfile-program`

### Requirement: Forced module backend dispatch for delete-directory handler
A test SHALL verify `mtp-tramp-handle-delete-directory` uses `mtp-backend-resolve-path` and calls `mtp-backend-delete-file` with vec when `mtp-backend-type` is `module`.

#### Scenario: delete-directory via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-delete-directory` is called on an empty directory
- **THEN** the handler resolves via `mtp-backend-resolve-path` and calls `mtp-backend-delete-file` with the Tramp connection vector

### Requirement: Forced CLI backend dispatch for make-directory handler
A test SHALL verify `mtp-tramp-handle-make-directory` uses path-index and calls `mtp-backend-make-directory` with the CLI program argument when `mtp-backend-type` is `cli`.

#### Scenario: make-directory via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-make-directory` is called
- **THEN** the handler resolves parent via path-index and calls `mtp-backend-make-directory` with `mtp-newfolder-program`

### Requirement: Forced module backend dispatch for make-directory handler
A test SHALL verify `mtp-tramp-handle-make-directory` uses `mtp-backend-resolve-path` and calls `mtp-backend-make-directory` with vec when `mtp-backend-type` is `module`.

#### Scenario: make-directory via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-make-directory` is called
- **THEN** the handler resolves parent via `mtp-backend-resolve-path` and calls `mtp-backend-make-directory` with the Tramp connection vector

### Requirement: Forced CLI backend dispatch for rename-file handler
A test SHALL verify `mtp-tramp-handle-rename-file` uses path-index and calls `mtp-backend-rename-file` with CLI program arguments when `mtp-backend-type` is `cli`.

#### Scenario: rename-file via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-rename-file` is called for a same-device MTP rename
- **THEN** the handler resolves via path-index and calls `mtp-backend-rename-file` with getfile, sendfile, and delfile program arguments

### Requirement: Forced module backend dispatch for rename-file handler
A test SHALL verify `mtp-tramp-handle-rename-file` uses `mtp-backend-resolve-path` and calls `mtp-backend-rename-file` with vec when `mtp-backend-type` is `module`.

#### Scenario: rename-file via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-rename-file` is called for a same-device MTP rename
- **THEN** the handler resolves via `mtp-backend-resolve-path` and calls `mtp-backend-rename-file` with the Tramp connection vector

### Requirement: Forced CLI backend dispatch for file-system-info handler
A test SHALL verify `mtp-tramp-handle-file-system-info` reads from device connection properties when `mtp-backend-type` is `cli`.

#### Scenario: file-system-info via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-file-system-info` is called
- **THEN** the handler reads `:storage-total` and `:storage-free` from the `"mtp-device"` connection property and does NOT call `mtp-module-storage-info`

### Requirement: Forced module backend dispatch for file-system-info handler
A test SHALL verify `mtp-tramp-handle-file-system-info` calls `mtp-module-storage-info` when `mtp-backend-type` is `module`.

#### Scenario: file-system-info via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-file-system-info` is called
- **THEN** the handler calls `mtp-module-storage-info` for a live device query

### Requirement: Forced CLI backend dispatch for copy-file handler
A test SHALL verify `mtp-tramp-handle-copy-file` uses path-index and CLI program arguments when `mtp-backend-type` is `cli`.

#### Scenario: copy-file local-to-device via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-handle-copy-file` is called for local-to-device
- **THEN** the handler resolves destination parent via path-index and calls `mtp-backend-send-file` with `mtp-sendfile-program`

### Requirement: Forced module backend dispatch for copy-file handler
A test SHALL verify `mtp-tramp-handle-copy-file` uses `mtp-backend-resolve-path` and sends with vec when `mtp-backend-type` is `module`.

#### Scenario: copy-file local-to-device via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-handle-copy-file` is called for local-to-device
- **THEN** the handler resolves destination via `mtp-backend-resolve-path` and calls `mtp-backend-send-file` with the Tramp connection vector

### Requirement: Forced CLI backend dispatch for maybe-open-connection
A test SHALL verify `mtp-tramp-maybe-open-connection` builds CLI cache (object-tree, path-index) and stores `"mtp-backend-type"` as `cli` when `mtp-backend-type` is `cli`.

#### Scenario: maybe-open-connection via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-tramp-maybe-open-connection` is called for a new connection
- **THEN** it calls `mtp-backend-list-folders` and `mtp-backend-list-files`, builds object-tree and path-index, and stores `"mtp-backend-type"` as `cli`

### Requirement: Forced module backend dispatch for maybe-open-connection
A test SHALL verify `mtp-tramp-maybe-open-connection` opens a device handle and skips object-tree build when `mtp-backend-type` is `module`.

#### Scenario: maybe-open-connection via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-tramp-maybe-open-connection` is called for a new connection
- **THEN** it calls `mtp-backend-open`, `mtp-module-storage-info`, stores the handle and storage-id, stores `"mtp-backend-type"` as `module`, and does NOT call `mtp-backend-list-files` or `mtp-backend-list-folders`

### Requirement: Forced CLI backend dispatch for disconnect
A test SHALL verify `mtp-disconnect` does NOT call `mtp-backend-close` when `mtp-backend-type` is `cli`.

#### Scenario: disconnect via forced CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-disconnect` is called
- **THEN** Tramp connection properties are flushed but `mtp-backend-close` is NOT called

### Requirement: Forced module backend dispatch for disconnect
A test SHALL verify `mtp-disconnect` calls `mtp-backend-close` with the device handle when `mtp-backend-type` is `module`.

#### Scenario: disconnect via forced module
- **WHEN** `mtp-backend-type` is `module` and `mtp-disconnect` is called
- **THEN** `mtp-backend-close` is called with the stored device handle

### Requirement: Existing test integrity
All ERT tests from TASK-003, 004, 007, 008, 009, 010, 012, 013, 014, 015 SHALL pass unmodified. No test SHALL have been deleted or had assertions removed during the TASK-030/031 refactor.

#### Scenario: Pre-refactor test count preserved
- **WHEN** the full ERT test suite is run
- **THEN** at least 215 tests exist (the pre-TASK-033 count) plus the new forced-backend tests

#### Scenario: make all passes
- **WHEN** `make all` is run
- **THEN** compile, lint, and test all pass with zero failures

### Requirement: Backend dispatch function routing
For each dispatch function in `mtp-backend.el`, forcing `mtp-backend-type` to `cli` SHALL route to the `-cli` suffixed function, and forcing to `module` SHALL route to the `mtp-module-*` function.

#### Scenario: dispatch routes detect to CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-backend-detect` is called
- **THEN** `mtp-backend-detect-cli` is called

#### Scenario: dispatch routes get-file to CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-backend-get-file` is called
- **THEN** `mtp-backend-get-file-cli` is called

#### Scenario: dispatch routes send-file to CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-backend-send-file` is called
- **THEN** `mtp-backend-send-file-cli` is called

#### Scenario: dispatch routes delete-file to CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-backend-delete-file` is called
- **THEN** `mtp-backend-delete-file-cli` is called

#### Scenario: dispatch routes make-directory to CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-backend-make-directory` is called
- **THEN** `mtp-backend-make-directory-cli` is called

#### Scenario: dispatch routes rename-file to CLI
- **WHEN** `mtp-backend-type` is `cli` and `mtp-backend-rename-file` is called
- **THEN** `mtp-backend-rename-file-cli` is called
