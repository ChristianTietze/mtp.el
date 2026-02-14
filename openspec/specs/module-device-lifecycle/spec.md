## Purpose

Define the interface and behavior for the dynamic module's device detection, lifecycle management, and storage enumeration functions.

## Requirements

### Requirement: mtp-module-detect returns list of device plists

The function `mtp-module-detect` SHALL call `LIBMTP_Detect_Raw_Devices` and return a list of plists. Each plist SHALL contain keys `:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id`. No required field SHALL be nil. When no devices are connected, the function SHALL return nil.

This is a subset of the CLI backend's device plist (from `mtp-backend-detect-cli`), which also includes `:storage-id`, `:storage-total`, and `:storage-free`. For the module backend, storage information is obtained separately via `mtp-module-storage-info`.

#### Scenario: Detect returns structurally valid plists

- **WHEN** `(mtp-module-detect)` is called and devices are present
- **THEN** every element in the returned list is a plist with all required keys (`:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id`) and no required field is nil

#### Scenario: Detect returns nil when no devices connected

- **WHEN** `(mtp-module-detect)` is called and no MTP devices are connected
- **THEN** the function returns nil

#### Scenario: Bus and devnum are integers

- **WHEN** `(mtp-module-detect)` returns device plists
- **THEN** `:bus` and `:devnum` values are integers, and `:vendor-id` and `:product-id` are integers

#### Scenario: Cross-verify detect matches CLI backend

- **WHEN** both `(mtp-module-detect)` and CLI `mtp-backend-detect` are called with a device connected
- **THEN** both return matching `:manufacturer`, `:model`, and `:serial` values for the same device

### Requirement: mtp-module-open returns user-ptr device handle

The function `mtp-module-open` SHALL take two integer arguments (BUS and DEVNUM), find the matching raw device via `LIBMTP_Detect_Raw_Devices`, call `LIBMTP_Open_Raw_Device_Uncached`, and return a `user-ptr` with a GC finalizer that calls `LIBMTP_Release_Device` and nullifies the internal pointer. The function SHALL signal `file-error` if no device matches the given bus/devnum or if the open call fails. The error message SHALL include the bus and devnum values.

#### Scenario: Open with valid bus/devnum returns user-ptr

- **WHEN** `(mtp-module-open BUS DEVNUM)` is called with a connected device's bus and devnum
- **THEN** it returns a `user-ptr` value and `(mtp-module-handle-alive-p result)` returns non-nil

#### Scenario: Open with nonexistent bus/devnum signals file-error

- **WHEN** `(mtp-module-open 255 255)` is called and no device exists at that bus/devnum
- **THEN** a `file-error` is signaled and the error message contains "255" (the bus or devnum value)

#### Scenario: Open error message includes identifying details

- **WHEN** `(mtp-module-open BUS DEVNUM)` signals an error
- **THEN** the error message contains both the bus number and device number

### Requirement: mtp-module-close releases device handle

The function `mtp-module-close` SHALL take a `user-ptr` device handle, call `LIBMTP_Release_Device`, nullify the internal pointer, and return `t`. It SHALL be safe to call multiple times — subsequent calls on an already-closed handle SHALL return `t` without error.

#### Scenario: Close returns t

- **WHEN** `(mtp-module-close handle)` is called on an open handle
- **THEN** it returns `t`

#### Scenario: Close is idempotent

- **WHEN** `(mtp-module-close handle)` is called twice on the same handle
- **THEN** both calls return `t` without error

#### Scenario: Handle not alive after close

- **WHEN** `(mtp-module-close handle)` is called
- **THEN** `(mtp-module-handle-alive-p handle)` returns nil

### Requirement: mtp-module-handle-alive-p checks handle validity

The function `mtp-module-handle-alive-p` SHALL take a `user-ptr` device handle and return non-nil if the internal device pointer is non-null, nil otherwise.

#### Scenario: Alive after open

- **WHEN** a handle is returned by `mtp-module-open`
- **THEN** `(mtp-module-handle-alive-p handle)` returns non-nil

#### Scenario: Not alive after close

- **WHEN** `(mtp-module-close handle)` has been called
- **THEN** `(mtp-module-handle-alive-p handle)` returns nil

#### Scenario: Not alive after GC collects unreferenced handle

- **WHEN** a handle returned by `mtp-module-open` is not referenced by any variable and `(garbage-collect)` is called
- **THEN** the GC finalizer releases the device (no crash, no leak)

### Requirement: mtp-module-storage-info returns storage plists

The function `mtp-module-storage-info` SHALL take a `user-ptr` device handle, call `LIBMTP_Get_Storage`, walk the linked list of storage volumes, and return a list of plists. Each plist SHALL contain keys `:id`, `:description`, `:capacity`, `:free-space`.

#### Scenario: Storage info returns valid plists

- **WHEN** `(mtp-module-storage-info handle)` is called on an open device handle
- **THEN** it returns a non-empty list where each element has `:id` (integer), `:description` (string), `:capacity` (integer), `:free-space` (integer)

#### Scenario: Storage info on closed handle signals error

- **WHEN** `(mtp-module-storage-info handle)` is called on a closed handle
- **THEN** a `file-error` is signaled

### Requirement: mtp-module-debug-level sets libmtp debug verbosity

The function `mtp-module-debug-level` SHALL take an integer argument (0-9), call `LIBMTP_Set_Debug` with that value, and return `t`. Level 0 disables debug output. Level 2+ enables USB traffic logging.

#### Scenario: Set debug level to 0

- **WHEN** `(mtp-module-debug-level 0)` is called
- **THEN** it returns `t` and libmtp debug output is disabled

#### Scenario: Set debug level to valid value

- **WHEN** `(mtp-module-debug-level 5)` is called
- **THEN** it returns `t`
