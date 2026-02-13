# connection-open Specification

## Purpose
TBD - created by archiving change connection-open. Update Purpose after archive.
## Requirements
### Requirement: Connection early return when already connected
The system SHALL return immediately from `mtp-tramp-maybe-open-connection` when a live dummy process already exists in the connection buffer, without re-detecting devices or re-fetching file listings.

#### Scenario: Already connected device returns early
- **WHEN** `mtp-tramp-maybe-open-connection` is called with a VEC whose connection buffer has a live process
- **THEN** the function returns without calling `mtp-backend-detect` or `mtp-backend-list-files`

### Requirement: Non-essential guard prevents connection during completion
The system SHALL check `tramp-connectable-p` at the start of `mtp-tramp-maybe-open-connection` and throw `non-essential` if it returns nil, preventing tab-completion from triggering device detection.

#### Scenario: Completion context does not trigger connection
- **WHEN** `non-essential` is bound to t and `mtp-tramp-maybe-open-connection` is called
- **THEN** the function throws `non-essential` without calling any backend functions

### Requirement: Single device auto-detection with empty host
The system SHALL auto-detect a single connected device when the host component of the Tramp filename vector is empty and exactly one MTP device is connected.

#### Scenario: Empty host with one device connected
- **WHEN** `mtp-tramp-maybe-open-connection` is called with an empty host and `mtp-backend-detect` returns exactly one device
- **THEN** the system uses that device, populates all connection properties, and creates a live dummy process

### Requirement: Error on no devices connected
The system SHALL signal `file-error` when `mtp-backend-detect` returns no devices.

#### Scenario: No MTP devices connected
- **WHEN** `mtp-tramp-maybe-open-connection` is called and `mtp-backend-detect` returns an empty list
- **THEN** a `file-error` is signaled with a message indicating no MTP devices are connected

### Requirement: Error on ambiguous empty host with multiple devices
The system SHALL signal `file-error` when the host is empty and multiple devices are connected, listing available device names in the error message.

#### Scenario: Empty host with multiple devices connected
- **WHEN** `mtp-tramp-maybe-open-connection` is called with an empty host and `mtp-backend-detect` returns two or more devices
- **THEN** a `file-error` is signaled with a message listing the available device names

### Requirement: Named host resolution by known device name
The system SHALL resolve a non-empty host by matching against `:name` values in `mtp-known-devices`, then against raw model names and serial numbers of connected devices.

#### Scenario: Host matches a known device name
- **WHEN** `mtp-tramp-maybe-open-connection` is called with host "Supernote_A5_X" and a device with that name exists in `mtp-known-devices` and is connected
- **THEN** the system uses that device and populates connection properties

#### Scenario: Host matches raw device model name
- **WHEN** `mtp-tramp-maybe-open-connection` is called with host "Supernote_A5_X" and no matching entry exists in `mtp-known-devices` but a connected device has `:name` "Supernote_A5_X"
- **THEN** the system uses that device and populates connection properties

#### Scenario: Host does not match any device
- **WHEN** `mtp-tramp-maybe-open-connection` is called with host "NoSuchDevice" and no connected device matches
- **THEN** a `file-error` is signaled with message "Device not found: NoSuchDevice"

### Requirement: Auto-registration of unknown devices
The system SHALL auto-register a connected device in `mtp-known-devices` when its serial number is not already present, generating a name from the model with spaces replaced by underscores and appending numeric suffixes for uniqueness.

#### Scenario: New device auto-registered
- **WHEN** a device with serial "ABC123" and model "Supernote A5 X" connects for the first time
- **THEN** an entry `("ABC123" . (:name "Supernote_A5_X" :bookmarks nil))` is added to `mtp-known-devices` and persisted via `customize-save-variable`

#### Scenario: Name collision gets numeric suffix
- **WHEN** a device with model "Supernote A5 X" connects and "Supernote_A5_X" already exists as a name in `mtp-known-devices`
- **THEN** the new device is registered with name "Supernote_A5_X_2"

### Requirement: Connection properties populated on open
The system SHALL store the device plist, object tree hash-table, path index hash-table, and root objects list as Tramp connection properties after a successful connection open.

#### Scenario: Connection properties set after open
- **WHEN** `mtp-tramp-maybe-open-connection` completes successfully
- **THEN** `tramp-get-connection-property` for `"mtp-device"` returns the device plist, `"mtp-object-tree"` returns a hash-table, `"mtp-path-index"` returns a hash-table, and `"mtp-root-objects"` returns a list of root object-ids

### Requirement: Dummy process created for connection buffer
The system SHALL create a pipe process via `make-pipe-process` in the Tramp connection buffer, satisfying `process-live-p` checks.

#### Scenario: Dummy process is alive after connection
- **WHEN** `mtp-tramp-maybe-open-connection` completes successfully
- **THEN** `(process-live-p (get-buffer-process (tramp-get-connection-buffer vec)))` returns t

### Requirement: UID and GID strings set to mtp
The system SHALL set both `"uid-string"` and `"gid-string"` connection properties to `"mtp"` during connection open.

#### Scenario: UID and GID are mtp
- **WHEN** `mtp-tramp-maybe-open-connection` completes successfully
- **THEN** `(tramp-get-connection-property vec "uid-string" nil)` returns `"mtp"` and `(tramp-get-connection-property vec "gid-string" nil)` returns `"mtp"`

### Requirement: Device register function in mtp.el
The function `mtp-device-register` in `mtp.el` SHALL accept a device plist and add it to `mtp-known-devices` if the serial is not already present, generating a unique name and persisting the change.

#### Scenario: Register new device
- **WHEN** `mtp-device-register` is called with a device plist having serial "NEW123" and model "Pixel 7"
- **THEN** `mtp-known-devices` contains entry `("NEW123" . (:name "Pixel_7" :bookmarks nil))`

#### Scenario: Already registered device is not modified
- **WHEN** `mtp-device-register` is called with a device plist whose serial already exists in `mtp-known-devices`
- **THEN** the existing entry is unchanged

