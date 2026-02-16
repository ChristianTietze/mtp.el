---
name: vm-ops
description: >
  QEMU Linux VM maintenance for mtp.el USB passthrough integration testing.
  Use when: starting/stopping the VM, diagnosing VM issues, running make
  targets inside the VM, modifying the VM startup routine (quickstart.sh),
  interfacing with the VM via SSH/emacsclient/tmux, running VM commands as
  background tasks, debugging USB passthrough problems, or adding new
  provisioning steps. Triggers on: "vm", "qemu", "start the vm", "stop the
  vm", "vm-doctor", "vm-eval", "usb passthrough", "test in the vm",
  "vm-start", "vm-quickstart", "vm-ssh".
---

# VM Operations

## Key Files

- `dev/vm/quickstart.sh` — main startup routine (all provisioning logic)
- `dev/vm/eval.sh` — run Elisp in VM daemon
- `dev/vm/doctor.sh` — diagnostics
- `dev/vm/ssh.sh` — reconnect tmux
- `dev/vm/stop.sh` — kill QEMU
- `dev/vm/logs-tail.sh`, `dev/vm/logs-copy.sh` — log access
- `vm/Makefile` — make target definitions
- `.vm/debian/` — VM state (disk, SSH keys, logs, PID)

## Make Targets

```
make vm-start              # headless start (VM_HEADLESS=1 AUTO_APPROVE=1)
make vm-start-mtp          # headless start with virtual MTP device (no real USB)
make vm-quickstart         # interactive start with USB device prompt
make vm-ssh                # reconnect to tmux session
make vm-stop               # kill QEMU
make vm-doctor             # diagnostics: kernel, tools, daemon, logs
make vm-eval EXPR='(...)'  # eval Elisp in VM daemon via emacsclient
make vm-logs-tail          # stream messages.log
make vm-logs-copy          # copy logs to host
```

## Environment Variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `USB_VID` / `USB_PID` | (none) | USB passthrough device (4-digit hex) |
| `USB_PROMPT` | `1` | `0` to skip device selection prompt |
| `AUTO_APPROVE` | `0` | `1` to skip all confirmation prompts |
| `VM_HEADLESS` | `0` | `1` to skip final SSH attach (for background use) |
| `MTP_DIR` | (none) | Host directory to expose as virtual MTP device via QEMU `usb-mtp` |
| `VM_ACCEL` | auto | Force QEMU accelerator (`tcg`/`hvf`/`kvm`) |
| `SSH_PORT` | `2222` | Host port forwarded to guest :22 |

## Running VM in Background

Always use `VM_HEADLESS=1` or `make vm-start` when running from Claude, because
quickstart ends with `exec ssh` which captures the terminal.

```sh
USB_VID=2207 USB_PID=0007 make vm-start   # real USB passthrough (Linux KVM only)
make vm-start-mtp                          # virtual MTP device (works everywhere)
```

Run as a background Bash task. Use `make vm-doctor` or `make vm-eval` to check
status afterward.

## SSH Access Pattern

All scripts use a common SSH options function. To run arbitrary commands:

```sh
ssh -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=.vm/debian/known_hosts \
    -o BatchMode=yes -o IdentitiesOnly=yes \
    -i .vm/debian/id_ed25519 \
    -p 2222 mtpdev@127.0.0.1 'COMMAND'
```

User fallback order: `mtpdev` > `debian` > `ubuntu`.

## Emacs Daemon Interface

- Daemon socket name: `mtp-dev`
- Started via `make interactive` inside a tmux session named `mtp-dev`
- `make vm-eval EXPR='(mtp-devices)'` runs emacsclient in the VM

## quickstart.sh Architecture

The startup routine runs these phases in order:

1. `show_preflight_and_confirm` — summary + user confirmation
2. `install_qemu_if_missing` / `install_seed_tools_if_missing`
3. `ensure_vm_assets` — SSH key, base image download, disk overlay, cloud-init ISO
4. `prompt_for_usb_selection` — interactive USB device picker
5. `start_vm` — launch QEMU (skips if already running)
6. `wait_for_ssh` — poll SSH transport + boot markers + key auth
7. `wait_for_cloud_init` — block until cloud-init finishes
8. `ensure_locale` — generate en_US.UTF-8 locale
9. `ensure_usb_kernel` — install standard kernel if cloud kernel lacks USB drivers
10. `verify_emacs_version` — ensure >= 29.2, install from backports if needed
11. `verify_mtp_tools` — ensure mtp-detect is available
12. `ensure_qemu_mtp_udev` — add udev rule for QEMU virtual MTP device (VID 46f4:0004)
13. `reset_usb_device` — `usbreset` if MTP device not responding (QEMU timing workaround)
14. `sync_repo` — tar+ssh the project into the VM
15. `start_emacs_tmux` — launch Emacs daemon in tmux
16. `attach_shell` or headless exit

To add a new provisioning step: add a function, then insert its call at the
appropriate position in the sequence at the bottom of the file.

## Cloud-Init Packages

Defined inline in `create_seed_iso()` as a YAML `packages:` list. Cloud-init
only runs on first boot; changes require `rm -rf .vm/debian` to take effect on
existing VMs. For existing VMs, add a runtime check function (like
`ensure_usb_kernel`) that installs the package if missing.

## Virtual MTP Device (macOS Workaround)

QEMU's built-in `usb-mtp` device emulates an MTP device backed by a host directory.
This bypasses USB passthrough entirely — works on macOS TCG without real hardware.

- VID=46f4, PID=0004 ("QEMU filesharing")
- Requires udev rule for unprivileged access (provisioned by `ensure_qemu_mtp_udev`)
- `make vm-start-mtp` sets `MTP_DIR` to the project root
- Full mtp.el pipeline works: `mtp-detect` → `mtp-devices` → `mtp-list-devices` → `mtp-files`

## Known Issues

### Cloud Kernel Lacks USB Drivers
The Debian cloud image (`debian-12-genericcloud-amd64`) ships a stripped kernel
(`*-cloud-amd64`) without USB/xHCI modules. `ensure_usb_kernel` installs
`linux-image-amd64`, sets GRUB to boot it via `grub-set-default`, reboots, then
removes the cloud kernel.

### QEMU TCG USB `set config` Error (macOS)
USB passthrough under QEMU TCG (software emulation, used on macOS Apple Silicon)
fails with `can't set config #1, error -32` (EPIPE on `SET_CONFIGURATION` USB
control transfer). This is a fundamental QEMU + macOS + libusb limitation — tested
with boot-time passthrough, QEMU monitor hot-plug, `guest-reset=false`, and
`usbreset`. All approaches produce the same error. `usbreset VID:PID` inside the
VM may temporarily fix it. The `reset_usb_device` function automates this attempt.

**USB passthrough works reliably on Linux hosts with KVM acceleration.** The VM
infrastructure is fully functional for that path. On macOS, the VM is useful for
compile/lint/test but not for real USB device testing.

### macOS Accelerator
Default is `tcg` (software). `hvf` (hardware) is available but unreliable for
USB passthrough. Set `PREFER_HVF=1` to try hvf first with tcg fallback.
