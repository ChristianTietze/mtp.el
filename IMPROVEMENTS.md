# Non-Critical Improvements

Collected during module track (Phase 7) implementation.

## Critical

- **No Tramp file-property caching in module handlers**: DD-12 says "module: no custom caching, Tramp file properties provide session cache" but the implementation uses zero `tramp-set-file-property`/`tramp-get-file-property` calls. Every `file-exists-p`, `file-attributes`, `directory-files-and-attributes` call does a full `mtp-backend-resolve-path` + `mtp-backend-list-dir` round-trip to libmtp. Dired listing a 50-file directory could mean 150+ libmtp round-trips instead of ~1. (TASK-031)

## Shelved

- **VM for USB integration testing on macOS** (`mtp-vm` branch): USB passthrough from a macOS host to a Linux VM guest fails with open-source hypervisors. macOS IOKit claims USB devices at the kernel level and libusb-based solutions cannot complete `SET_CONFIGURATION` handoff to the guest. Tested: QEMU TCG, QEMU HVF, UTM (QEMU-based). Apple Virtualization.framework has no USB passthrough support at all. **Parallels Desktop works** (`parallels-vm` branch) — its proprietary USB stack bypasses IOKit limitations and successfully passes USB devices to the guest. The branch has full remote testing infrastructure (tmux sessions, visual/integration test targets, log streaming). Alternative: test on the macOS host directly or a Linux machine with KVM.

## Nice to Have

- **Virtual storage directories**: The current multi-storage approach merges all storages into a flat namespace (storage_id=0 for reads, parent's storage-id for writes). GVFS, Windows Explorer, and Android File Transfer instead show separate top-level virtual directories per storage (e.g., "Internal Storage/", "SD Card/") using storage descriptions from `LIBMTP_Get_Storage()`. This avoids potential name collisions across storages and matches user expectations on multi-storage Android devices. Would require synthesizing virtual directory entries at the root level and routing operations by storage prefix. (TASK-027)
