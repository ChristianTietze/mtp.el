#!/bin/sh
set -eu

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VM_DIR="${VM_DIR:-$PROJECT_DIR/.vm/debian}"
SSH_PORT="${SSH_PORT:-2222}"
VM_USER="${VM_USER:-mtpdev}"
SSH_KEY="${SSH_KEY:-$VM_DIR/id_ed25519}"
KNOWN_HOST_ENTRY="[127.0.0.1]:$SSH_PORT"

if command -v ssh-keygen >/dev/null 2>&1; then
    ssh-keygen -R "$KNOWN_HOST_ENTRY" -f "$VM_DIR/known_hosts" >/dev/null 2>&1 || true
fi

pick_user() {
    for user in "$VM_USER" debian ubuntu; do
        if ssh \
            -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile="$VM_DIR/known_hosts" \
            -o IdentitiesOnly=yes \
            -i "$SSH_KEY" \
            -o ConnectTimeout=3 \
            -o BatchMode=yes \
            -p "$SSH_PORT" \
            "${user}@127.0.0.1" "echo ok" >/dev/null 2>&1; then
            printf '%s' "$user"
            return 0
        fi
    done
    return 1
}

USER_CHOSEN="$(pick_user || true)"
if [ -z "$USER_CHOSEN" ]; then
    echo "Could not authenticate to VM using users: $VM_USER, debian, ubuntu"
    exit 1
fi

if [ -n "${VM_PROJECT_DIR:-}" ]; then
    REMOTE_PROJECT_DIR="$VM_PROJECT_DIR"
else
    REMOTE_PROJECT_DIR="/home/$USER_CHOSEN/src/mtp.el"
fi
REMOTE_LOG_ROOT="${REMOTE_LOG_ROOT:-$REMOTE_PROJECT_DIR/test/.run}"
LOCAL_LOG_DIR="${LOCAL_LOG_DIR:-$VM_DIR/logs/latest}"

mkdir -p "$LOCAL_LOG_DIR"
rm -rf "$LOCAL_LOG_DIR"/*

echo "Copying logs from VM:${REMOTE_LOG_ROOT}"
echo "Destination: $LOCAL_LOG_DIR"

ssh \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile="$VM_DIR/known_hosts" \
    -o IdentitiesOnly=yes \
    -i "$SSH_KEY" \
    -p "$SSH_PORT" \
    "${USER_CHOSEN}@127.0.0.1" \
    "test -d '$REMOTE_LOG_ROOT' && tar -C '$REMOTE_LOG_ROOT' -cf - ." \
    | tar -C "$LOCAL_LOG_DIR" -xf -

echo "Copied VM logs to $LOCAL_LOG_DIR"
