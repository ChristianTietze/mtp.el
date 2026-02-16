# Parallels Desktop VM for MTP Integration Testing

## Context

USB passthrough from macOS to a Linux VM guest fails across all QEMU-based
hypervisors (TCG, HVF, UTM) due to macOS IOKit claiming devices at the kernel
level — `SET_CONFIGURATION` fails with error -32. See `docs/vm-testing.md` on
the `mtp-vm` branch for the full QEMU investigation.

Parallels Desktop uses its own USB stack (not libusb), bypassing this
limitation. This document captures the CLI commands needed to automate a
Parallels-based VM for real MTP device testing.

**Status: Verified working.** The Supernote is fully accessible via MTP inside
an ARM64 Debian 13 Parallels VM on Apple Silicon.

## Environment

```
$ prlctl --version
prlctl version 26.1.1 (57288)

$ prlsrvctl info | head -5
ID: {2f873552-3b77-4861-abe7-d887f4c8677d}
Hostname: 127.0.0.1
OS: macOS 26.2(25C56)
Version: Desktop 26.1.1-57288
Build flags: external
```

CLI (`prlctl`, `prlsrvctl`) requires Pro, Business, or Enterprise edition.

## USB Device Discovery

```
$ prlsrvctl usb list
Device: 'Supernote Nomad #3'  :
  Name: 'Supernote Nomad #3'
  System name: '20100000|2207|0007|high|--|SN100C10004504'
  Autoconnect-Action: ask
  Present-On-Host: YES
  Connected-To-Vm: NO
  Compatible-with-macOS-VM: YES
```

System name format: `location|VID|PID|speed|--|serial`

The Supernote (VID=2207, PID=0007) is detected and marked compatible.

## Setup Walkthrough (Verified)

### 1. Create VM

```
$ prlctl create mtp-test -d debian
Creating the virtual machine...
Generate the VM configuration for debian.
The VM has been successfully created.
```

Creates an ARM64 VM (native on Apple Silicon) with Apple Hypervisor acceleration.

Available Linux distributions: `debian`, `ubuntu`, `fedora-core`, `opensuse`,
`linux-2.6`, `linux`.

### 2. Attach Install Media

`-d debian` creates an empty VM — no OS preinstalled.

```
$ curl -L -o /tmp/debian-arm64-netinst.iso \
    https://cdimage.debian.org/debian-cd/current/arm64/iso-cd/debian-13.3.0-arm64-netinst.iso

$ prlctl set mtp-test --device-set cdrom0 --image /tmp/debian-arm64-netinst.iso --connect
```

### 3. Install Debian (Interactive)

```
$ prlctl start mtp-test
```

The Debian installer runs in the Parallels GUI window. Key choices:

- Hostname: `mtp-test`
- Domain: leave blank
- User: `mtpdev` / `mtpdev` (sudoer, no root account)
- Partitioning: guided, entire disk
- Software: **SSH server** + **standard system utilities** (deselect desktop)

### 4. Post-Install SSH Setup

`prlctl exec` requires Parallels Tools, which aren't installed yet. Use SSH.

```
$ prlctl list -i mtp-test | grep 'IP Addr'
  IP Addresses: 10.211.55.36

$ ssh-keygen -t ed25519 -f /tmp/mtp-vm-key -N ''

$ expect -c "
spawn ssh -o StrictHostKeyChecking=no -o PubkeyAuthentication=no mtpdev@10.211.55.36 \
  {mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys}
expect {password:}
send {mtpdev\r}
expect eof
" < /tmp/mtp-vm-key.pub
```

Enable passwordless sudo:

```
$ expect -c "
spawn ssh -o StrictHostKeyChecking=no -o PubkeyAuthentication=no -t mtpdev@10.211.55.36 \
  {echo 'mtpdev ALL=(ALL) NOPASSWD: ALL' | sudo tee /etc/sudoers.d/mtpdev}
expect {password:}; send {mtpdev\r}
expect {password}; send {mtpdev\r}
expect eof
"
```

Verify:

```
$ ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 'sudo whoami'
root
```

### 5. Assign Supernote USB

```
$ prlsrvctl usb set '20100000|2207|0007|high|--|SN100C10004504' mtp-test
setting autoconnect of '...' to 'mtp-test'
The Server has been successfully configured.
```

**Important:** On first USB assignment, macOS shows a permission dialog asking
to allow Parallels to access the USB device. This must be approved manually.

The device also needs to be explicitly connected to a running VM:

```
$ prlctl set mtp-test --device-connect 'Supernote Nomad #3'
Connect device: Supernote Nomad #3
The device successfully connected
```

### 6. Provision

```
$ ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 \
    'sudo apt-get update -qq && \
     sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
       mtp-tools libmtp-dev emacs-nox make git'
```

### 7. Verify USB Passthrough

```
$ ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 'lsusb'
Bus 001 Device 002: ID 2207:0007 Fuzhou Rockchip Electronics Company Supernote Nomad

$ ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 'mtp-detect 2>&1 | head -10'
libmtp version: 1.1.22

Listing raw device(s)
Device 0 (VID=2207 and PID=0007) is a Various Anbernic RG353P (MTP).
   Found 1 device(s):
   Various: Anbernic RG353P (MTP) (2207:0007) @ bus 1, dev 2
Attempting to connect device(s)
Android device detected, assigning default bug flags
```

No `SET_CONFIGURATION` errors — Parallels USB passthrough works.

### 8. Sync Project and Test

```
$ tar -C /path/to/mtp.el -cf - --exclude='.vm' --exclude='.git' . | \
    ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 'mkdir -p ~/mtp.el && tar -C ~/mtp.el -xf -'

$ ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 'cd ~/mtp.el && make all 2>&1 | tail -5'
Ran 210 tests, 208 results as expected, 0 unexpected, 2 skipped

$ ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36 \
    'cd ~/mtp.el && emacs --batch --init-directory=dev -L lisp -l mtp.el \
     --eval "(message \"%S\" (mtp-devices))"' 2>&1
((:manufacturer "Supernote" :model "Supernote A5 X2 Manta"
  :name "Supernote_A5_X2_Manta"
  :serial "61A3BA12C3A9BA9262921A907278B6C5"
  :bus 1 :devnum 2 :storage-id 65537
  :storage-total 26096959488 :storage-free 22681513984))
```

Full mtp.el pipeline works with the real Supernote device.

## Quick Reference

| Command | Purpose |
|---|---|
| `prlctl start mtp-test` | Boot VM |
| `prlctl stop mtp-test` | Graceful shutdown |
| `prlctl stop mtp-test --kill` | Force stop |
| `prlctl status mtp-test` | Check state |
| `prlctl list -i mtp-test \| grep IP` | Get VM IP |
| `prlsrvctl usb list` | List USB devices |
| `prlctl set mtp-test --device-connect 'Supernote Nomad #3'` | Connect USB to running VM |
| `prlsrvctl usb del '<system-name>'` | Remove USB assignment |
| `ssh -i /tmp/mtp-vm-key mtpdev@10.211.55.36` | SSH into VM |

## VM Configuration Summary

| Property | Value |
|---|---|
| VM name | `mtp-test` |
| Guest OS | Debian 13 (Trixie) ARM64 |
| Hypervisor | Apple (Hypervisor.framework) |
| CPUs | 2 |
| RAM | 2048 MB |
| Disk | 64 GB (expandable) |
| Network | Shared (NAT), IP 10.211.55.36 |
| USB | 3.0 enabled |
| User | `mtpdev` (NOPASSWD sudo) |
| SSH key | `/tmp/mtp-vm-key` |

## Advantages Over QEMU Approach

| | QEMU (mtp-vm branch) | Parallels |
|---|---|---|
| USB passthrough | Broken on macOS (error -32) | Works (own USB stack) |
| Acceleration | TCG (slow, software emulation) | Apple Hypervisor (native speed) |
| Guest commands | SSH required | `prlctl exec` (with Tools) or SSH |
| File sharing | `tar+ssh` sync | Shared folders or tar+ssh |
| OS install | Automated (cloud-init) | Interactive (Debian installer) |
| Cost | Free | Requires Pro/Business license |
| Test speed | 4.5s for 210 tests | 1.2s for 210 tests |

## Open Questions

- Can `prlsrvctl usb set` match by VID:PID wildcard (for different serial
  numbers across devices)?
- Installing Parallels Tools would enable `prlctl exec` (no SSH needed) and
  shared folders — worth the added complexity?
- The macOS USB permission dialog appears once per device — does it persist
  across reboots or need re-approval?

## References

- [Parallels CLI Developer Guide](https://docs.parallels.com/parallels-desktop-developers-guide/command-line-interface-utility)
- [USB Device Management](https://docs.parallels.com/parallels-desktop-developers-guide/command-line-interface-utility/manage-parallels-desktop-from-cli/usb-devices)
- [prlctl-usb helper](https://github.com/Starefossen/prlctl-usb) — third-party wrapper for USB connect/disconnect
- [Parallels prlctl-scripts](https://github.com/Parallels/prlctl-scripts) — official automation examples
