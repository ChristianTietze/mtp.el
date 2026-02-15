# Linux USB E2E Recipe (QEMU + Debian Minimal)

This recipe gives contributors a repeatable Linux setup for manual and automated
end-to-end testing with a real USB-connected MTP device.

It is intentionally generic: QEMU works on macOS, Linux, and Windows.

## Goals

- Run `mtp.el` inside Linux with real USB passthrough.
- Keep setup lightweight (Debian minimal + terminal Emacs).
- Provide a baseline that community contributors can reproduce.

## One-Command Quickstart

From repository root:

```sh
make vm-quickstart
```

`vm-quickstart` will auto-detect host USB devices (`mtp-detect` first, then
`lsusb`) and prompt you to select one for passthrough.

It also prints a short preflight summary and asks for confirmation before
expensive setup actions (package installs, Debian image download, VM disk creation).

If you prefer explicit IDs:

```sh
make vm-quickstart USB_VID=04e8 USB_PID=6860
```

What this does:

- Installs QEMU if missing (best-effort via `brew`/`apt`).
- Downloads Debian cloud image (first run only).
- Creates a cloud-init seeded VM with Emacs from backports, preferring `emacs-nox` when version 30+ is available (else `emacs`), plus `tmux`, `libmtp`, and build tools.
- Boots QEMU with USB passthrough (`USB_VID`/`USB_PID`).
- Waits for guest boot readiness (cloud-init/ssh marker) before key-auth loops.
- Syncs the current repository into the VM.
- Starts `make interactive` in a VM tmux session and runs `mtp-list-devices`.
- SSH-attaches you directly to that tmux session.

Reconnect later:

```sh
make vm-ssh
```

Stop VM:

```sh
make vm-stop
```

Run VM diagnostics (smart status + tool checks + recent logs):

```sh
make vm-doctor
```

Evaluate an Emacs expression in the VM daemon:

```sh
make vm-eval EXPR='(mtp-devices)'
```

Disable prompt mode (CI/non-interactive):

```sh
make vm-quickstart USB_PROMPT=0
```

Auto-approve setup actions (for automation):

```sh
make vm-quickstart AUTO_APPROVE=1 USB_PROMPT=0
```

Force software acceleration (helpful on some macOS/QEMU combinations):

```sh
make vm-quickstart VM_ACCEL=tcg
```

If first boot is slow, increase SSH wait timeout (seconds):

```sh
make vm-quickstart SSH_WAIT_TIMEOUT=1200
```

If cloud-init is slow, increase boot-marker wait timeout (seconds):

```sh
make vm-quickstart BOOT_WAIT_TIMEOUT=900
```

## 1. Host Prerequisites

- QEMU (`qemu-system-x86_64`, `qemu-img`)
- Debian netinst ISO
- A USB cable + MTP device

On macOS (Homebrew):

```sh
brew install qemu
```

On Debian/Ubuntu host:

```sh
sudo apt-get update
sudo apt-get install -y qemu-system-x86 qemu-utils
```

## 2. Manual Path (If You Prefer Step-by-Step)

### Create a VM disk

Run QEMU with the Debian ISO attached:

```sh
DEBIAN_ISO=/path/to/debian-*-netinst.iso dev/vm/run-qemu.sh
```

Install a minimal system (SSH server optional but recommended), then reboot.

After install, start without ISO:

```sh
dev/vm/run-qemu.sh
```

### Enable USB passthrough

Find vendor/product IDs on host:

```sh
lsusb
```

Start VM with USB passthrough:

```sh
USB_VID=04e8 USB_PID=6860 dev/vm/run-qemu.sh
```

Notes:

- Use lowercase hex without `0x`.
- Only one process should own the device at a time.
- If passthrough fails, disconnect other MTP clients on host.

### Provision guest for mtp.el

Inside Debian VM (after cloning repo), run:

```sh
sudo dev/vm/provision-debian.sh
```

This installs:

- Emacs from backports: prefer `emacs-nox` if 30+, else `emacs` (minimum target >=29.2)
- `tmux`
- `libmtp` tools/libs (`libmtp-*` + `mtp-tools`, including `mtp-detect`)
- build dependencies (`build-essential`, `pkg-config`, `git`, `usbutils`)

Then log out/login so group membership updates apply.

### Verify device in guest

Inside guest:

```sh
lsusb
mtp-detect
```

`mtp-detect` should list your connected device.

### Run tests

Unit/lint/compile:

```sh
make all
```

Integration tests against real device:

```sh
make test-integ
```

tmux-driven E2E harness:

```sh
test/test-integ-tmux.sh
```

Logs are written under `test/.run/`.

## 3. Recommended Contributor Workflow

1. Keep one reusable Debian VM image.
2. Use `USB_VID`/`USB_PID` passthrough only when running E2E.
3. Run `make test` for fast checks, `make test-integ` before PRs touching USB/device flow.
4. Attach `test/.run/...` logs when reporting Linux-specific issues.
