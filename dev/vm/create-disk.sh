#!/bin/sh
set -eu

VM_DIR="${VM_DIR:-.vm/debian}"
DISK_IMAGE="${DISK_IMAGE:-$VM_DIR/debian.qcow2}"
DISK_SIZE="${DISK_SIZE:-32G}"
QEMU_IMG="${QEMU_IMG:-qemu-img}"

mkdir -p "$VM_DIR"

if [ -f "$DISK_IMAGE" ]; then
    echo "Disk already exists: $DISK_IMAGE"
    exit 0
fi

"$QEMU_IMG" create -f qcow2 "$DISK_IMAGE" "$DISK_SIZE"
echo "Created: $DISK_IMAGE ($DISK_SIZE)"
