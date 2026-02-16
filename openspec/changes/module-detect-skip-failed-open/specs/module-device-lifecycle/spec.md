## MODIFIED Requirements

### Requirement: mtp-module-detect returns list of device plists

The function `mtp-module-detect` SHALL call `LIBMTP_Detect_Raw_Devices` and, for each raw device, attempt `LIBMTP_Open_Raw_Device_Uncached`. Devices that fail to open SHALL be skipped. For successfully opened devices, the function SHALL read MTP-level metadata and return a list of plists. Each plist SHALL contain keys `:manufacturer`, `:model`, `:serial`, `:bus`, `:devnum`, `:vendor-id`, `:product-id`. No required field SHALL be nil. When no devices are connected or all devices fail to open, the function SHALL return nil.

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

#### Scenario: Detect skips devices that fail to open

- **WHEN** `LIBMTP_Detect_Raw_Devices` finds N raw devices but M of them fail `LIBMTP_Open_Raw_Device_Uncached`
- **THEN** the returned list contains N-M devices (only successfully opened ones)

#### Scenario: Detect returns nil when all devices fail to open

- **WHEN** `LIBMTP_Detect_Raw_Devices` finds raw devices but all fail `LIBMTP_Open_Raw_Device_Uncached`
- **THEN** the function returns nil
