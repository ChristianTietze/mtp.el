# VM-Based MTP Testing

## Overview

A QEMU x86_64 Linux VM provides an isolated environment for integration testing
of mtp.el. The VM infrastructure lives in `dev/vm/` (scripts) and `vm/Makefile`
(targets). VM state persists in `.vm/debian/` (gitignored).

## Quick Start

```sh
make vm-start-mtp     # virtual MTP device, no real hardware needed
make vm-eval EXPR='(mtp-devices)'
make vm-ssh           # attach to tmux session
make vm-stop
```

## Two Modes of Operation

### Virtual MTP Device (macOS-compatible)

`make vm-start-mtp` uses QEMU's built-in `usb-mtp` device, which emulates a
real MTP device backed by a host directory (the project root). This works on any
platform including macOS with TCG (software emulation).

- Device identity: VID=46f4, PID=0004, "QEMU Virtual MTP"
- The full mtp.el pipeline works: `mtp-detect` → `mtp-devices` → `mtp-files`
- Requires a udev rule for unprivileged access (provisioned automatically by
  `ensure_qemu_mtp_udev` in quickstart.sh)

### USB Passthrough (Linux KVM only)

`USB_VID=2207 USB_PID=0007 make vm-start` passes a real USB device into the VM.
This only works on Linux hosts with KVM acceleration.

**Does not work on macOS.** QEMU TCG on macOS cannot complete
`SET_CONFIGURATION` on USB devices passed through via `-device usb-host`. The
guest kernel reports `can't set config #1, error -32` (EPIPE). This was
confirmed with:

- Boot-time passthrough (`-device usb-host,vendorid=...,productid=...`)
- QEMU monitor hot-plug (`device_add usb-host,...`)
- `guest-reset=false` parameter
- `usbreset` inside the guest
- sysfs `bConfigurationValue` write

All produce the same error. The root cause is in QEMU's TCG USB emulation layer
on macOS — the `SET_CONFIGURATION` control transfer fails at the libusb level.

## VM Architecture

### Boot Sequence

`quickstart.sh` orchestrates the full lifecycle:

1. Install QEMU and cloud-init tools if missing
2. Download Debian 12 genericcloud image, create disk overlay, generate
   cloud-init ISO with SSH key and packages
3. Launch QEMU with virtio devices, port-forwarded SSH, and optional USB/MTP
4. Wait for SSH + cloud-init completion
5. Provision: locale, kernel upgrade (cloud→standard for USB drivers), Emacs,
   libmtp tools, udev rules
6. Sync project repository via tar+ssh
7. Start Emacs daemon in tmux session

### Cloud Kernel vs Standard Kernel

The Debian `genericcloud` image ships a `*-cloud-amd64` kernel stripped of USB,
xHCI, and many hardware modules. `ensure_usb_kernel` detects this and:

1. Installs `linux-image-amd64` (standard kernel)
2. Sets it as GRUB default via `grub-set-default`
3. Reboots and waits for SSH
4. Removes the cloud kernel

This runs once; the standard kernel persists across VM restarts.

### SSH Access

All scripts share common SSH options:

- Key: `.vm/debian/id_ed25519` (generated on first run)
- Known hosts: `.vm/debian/known_hosts` (auto-managed, `StrictHostKeyChecking=no`)
- Port: 2222 (forwarded to guest :22)
- User fallback: `mtpdev` → `debian` → `ubuntu`

### QEMU Monitor

A Unix socket at `.vm/debian/monitor.sock` provides HMP access:

```sh
socat - UNIX-CONNECT:.vm/debian/monitor.sock
```

Useful commands: `info usb`, `info qtree`, `device_add`, `device_del`.

## Troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `LC_ALL: cannot change locale` | macOS SSH forwards `LC_ALL` | VM scripts `unset LC_ALL`; `ensure_locale` generates `en_US.UTF-8` |
| `libusb_open() failed!: Permission denied` | QEMU MTP VID not in udev rules | `ensure_qemu_mtp_udev` adds `99-qemu-mtp.rules` |
| `can't set config #1, error -32` | QEMU TCG USB limitation (macOS) | Use `make vm-start-mtp` instead of USB passthrough |
| No USB devices in `lsusb` | Cloud kernel lacks USB drivers | `ensure_usb_kernel` installs standard kernel |
| `mtp-detect` finds 0 devices | Device timing after boot | `reset_usb_device` runs `usbreset` |
