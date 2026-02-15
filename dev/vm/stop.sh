#!/bin/sh
set -eu

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VM_DIR="${VM_DIR:-$PROJECT_DIR/.vm/debian}"
QEMU_PIDFILE="$VM_DIR/qemu.pid"

if [ ! -f "$QEMU_PIDFILE" ]; then
    echo "No VM pidfile at $QEMU_PIDFILE"
    exit 0
fi

PID="$(cat "$QEMU_PIDFILE")"
if kill -0 "$PID" >/dev/null 2>&1; then
    kill "$PID"
    echo "Stopped VM (pid $PID)"
else
    echo "Stale pidfile (pid $PID not running)"
fi

rm -f "$QEMU_PIDFILE"
