## 1. Device Registration (mtp.el)

- [ ] 1.1 Implement `mtp-device-register` in mtp.el: accept device plist, check serial against `mtp-known-devices`, generate unique name (spaces to underscores, `_2`/`_3` suffix on collision), add entry, persist via `customize-save-variable`
- [ ] 1.2 Add ERT tests for `mtp-device-register`: new device registered, duplicate serial skipped, name collision gets suffix

## 2. Connection Open Core (mtp-tramp.el)

- [ ] 2.1 Implement `mtp-tramp-maybe-open-connection` skeleton: non-essential guard via `tramp-connectable-p`, early return if process alive, call `mtp-backend-detect`
- [ ] 2.2 Implement host resolution logic: empty host + 1 device = auto-detect, empty host + N devices = error listing names, non-empty host = match known-devices `:name` then raw device properties, no match = file-error
- [ ] 2.3 Integrate device auto-registration: call `mtp-device-register` for unregistered devices after host resolution
- [ ] 2.4 Implement cache population: call `mtp-backend-list-files`, build object tree and path index via existing TASK-006a functions, store as connection properties (`mtp-device`, `mtp-object-tree`, `mtp-path-index`, `mtp-root-objects`)
- [ ] 2.5 Create dummy pipe process via `make-pipe-process` in connection buffer, set process sentinel, set `uid-string` and `gid-string` to `"mtp"`

## 3. Tests (test/mtp-test.el)

- [ ] 3.1 Add ERT test: single device auto-detect with empty host — mock `mtp-backend-detect` and `mtp-backend-list-files`, verify connection properties populated and dummy process alive
- [ ] 3.2 Add ERT test: no devices connected — mock `mtp-backend-detect` returning nil, verify `file-error` signaled
- [ ] 3.3 Add ERT test: multiple devices with empty host — mock detect returning 2 devices, verify `file-error` with device names in message
- [ ] 3.4 Add ERT test: named host resolution — mock detect with known device, verify correct device selected and properties set
- [ ] 3.5 Add ERT test: named host not found — mock detect, verify `file-error` "Device not found"
- [ ] 3.6 Add ERT test: already connected returns early — set up live process, call again, verify no backend calls

## 4. Validation

- [ ] 4.1 Run `make all` (compile + lint + test) and verify all pass
