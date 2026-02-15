#!/bin/sh
set -eu

QEMU_BIN="${QEMU_BIN:-qemu-system-x86_64}"
VM_DIR="${VM_DIR:-.vm/debian}"
DISK_IMAGE="${DISK_IMAGE:-$VM_DIR/debian.qcow2}"
SSH_PORT="${SSH_PORT:-2222}"
MEMORY_MB="${MEMORY_MB:-4096}"
SMP_CPUS="${SMP_CPUS:-4}"
DEBIAN_ISO="${DEBIAN_ISO:-}"
USB_VID="${USB_VID:-}"
USB_PID="${USB_PID:-}"

detect_accel() {
    os="$(uname -s)"
    case "$os" in
        Linux)
            if [ -e /dev/kvm ]; then
                printf '%s' "kvm"
                return 0
            fi
            ;;
        Darwin)
            printf '%s' "hvf"
            return 0
            ;;
        MINGW*|MSYS*|CYGWIN*)
            printf '%s' "whpx"
            return 0
            ;;
    esac
    printf '%s' "tcg"
}

if [ ! -f "$DISK_IMAGE" ]; then
    echo "Missing disk image: $DISK_IMAGE"
    echo "Create one with: dev/vm/create-disk.sh"
    exit 1
fi

ACCEL="$(detect_accel)"
CPU_ARG="max"
if [ "$ACCEL" != "tcg" ]; then
    CPU_ARG="host"
fi

set -- \
    -name mtp-dev-vm \
    -machine "q35,accel=$ACCEL" \
    -m "$MEMORY_MB" \
    -smp "$SMP_CPUS" \
    -cpu "$CPU_ARG" \
    -drive "if=virtio,file=$DISK_IMAGE,format=qcow2" \
    -device qemu-xhci \
    -netdev "user,id=net0,hostfwd=tcp::$SSH_PORT-:22" \
    -device virtio-net-pci,netdev=net0 \
    -nographic

if [ -n "$DEBIAN_ISO" ]; then
    set -- "$@" -cdrom "$DEBIAN_ISO" -boot order=d
fi

if [ -n "$USB_VID" ] && [ -n "$USB_PID" ]; then
    set -- "$@" -device "usb-host,vendorid=0x$USB_VID,productid=0x$USB_PID"
fi

echo "Starting QEMU (accel=$ACCEL, ssh=localhost:$SSH_PORT)"
"$QEMU_BIN" "$@"
