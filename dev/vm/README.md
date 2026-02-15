# Linux VM Workflow (QEMU)

This is the easiest way to validate Linux behavior from a non-Linux host
(macOS/Windows) without setting up a separate Linux machine.

It is aimed at contributors who want to check USB/MTP behavior end-to-end.

## TL;DR

If this is your first time, run these from repo root:

```sh
make vm-quickstart
make vm-doctor
make vm-logs-tail
```

Then in VM Emacs:

1. `M-x mtp-list-devices`
2. Try browse/copy/delete operations
3. Run `make test-integ` in the VM shell if needed

Useful follow-ups:

- Reconnect to session: `make vm-ssh`
- Copy logs to host: `make vm-logs-copy`
- Stop VM: `make vm-stop`

## Why this exists

- CI catches regressions, but cannot reliably test your physical USB device.
- This VM flow gives a reproducible Linux environment on your host machine.
- It supports USB passthrough and interactive Emacs sessions.
- It avoids requiring every contributor to maintain a full Linux host.

## What this gives you

- One-command VM startup and provisioning.
- Optional interactive USB device selection (VID:PID passthrough).
- Emacs started in the VM in interactive mode (`make interactive`).
- Quick host-side tooling to:
  - reconnect to session,
  - tail logs,
  - copy logs,
  - run health checks,
  - evaluate Emacs Lisp in the VM daemon.

## Prerequisites

- `make`
- QEMU (`qemu-system-x86_64`, `qemu-img`)
- Internet access for Debian package installs (first provisioning run)

The quickstart can attempt to install QEMU automatically (`brew`/`apt`) when missing.

## Fast start

From repo root:

```sh
make vm-quickstart
```

This will:

1. Prepare local VM assets under `.vm/debian/`.
2. Prompt for USB passthrough device (if available).
3. Boot the VM.
4. Wait for guest boot/cloud-init readiness.
5. Ensure Emacs is installed (target `>=29.2`; prefers `emacs-nox` if 30+ is available).
6. Ensure MTP CLI tools are installed (`mtp-tools`, including `mtp-detect`).
7. Sync this repo into the guest.
8. Start Emacs interactive session in VM tmux.
9. Attach your terminal to that tmux session over SSH.

## Command reference

All commands are run from repository root.

- `make vm-quickstart`
  - Full bootstrap + attach.
- `make vm-ssh`
  - Reconnect to the VM tmux session.
- `make vm-stop`
  - Stop the VM process.
- `make vm-logs-tail`
  - Follow VM-side run logs (`messages.log` by default).
- `make vm-logs-copy`
  - Copy VM logs from guest `test/.run` to host `.vm/debian/logs/latest`.
- `make vm-doctor`
  - Smart diagnostics: cloud-init, tool presence, Emacs daemon probe, recent logs.
- `make vm-eval EXPR='(mtp-devices)'`
  - Run `emacsclient` Lisp expression in VM daemon (`mtp-dev`).

## Host <-> VM Emacs server interaction

The VM starts Emacs daemon/session via:

- guest command: `make interactive`
- daemon/socket name: `mtp-dev`

From host, simplest interfaces are:

1. `make vm-eval EXPR='(mtp-devices)'`
2. `make vm-doctor`
3. `make vm-logs-tail`

These commands handle:

- SSH key usage,
- user fallback (`mtpdev`, `debian`, `ubuntu`),
- known_hosts rotation for local forwarded endpoint.

## Typical Linux compatibility flow

1. Connect physical device to host.
2. Run `make vm-quickstart`.
3. In VM Emacs, run `M-x mtp-list-devices`.
4. Exercise browse/copy/delete operations.
5. In another host terminal:
   - `make vm-logs-tail` (live logs), or
   - `make vm-logs-copy` (snapshot logs).
6. Run integration checks in VM:
   - `make test-integ`
   - `make test-integ-tmux`

## Useful overrides

- Explicit USB passthrough:
  - `make vm-quickstart USB_VID=2207 USB_PID=0007`
- Disable interactive prompts:
  - `make vm-quickstart AUTO_APPROVE=1 USB_PROMPT=0`
- Force software acceleration:
  - `make vm-quickstart VM_ACCEL=tcg`
- Increase slow boot waits:
  - `make vm-quickstart SSH_WAIT_TIMEOUT=1200 BOOT_WAIT_TIMEOUT=900`

## Notes for new contributors

- VM state is persistent in `.vm/debian/debian.qcow2`.
- Installed packages (including Emacs) are cached across reboots.
- Delete `.vm/debian/` only if you intentionally want a fresh VM.
