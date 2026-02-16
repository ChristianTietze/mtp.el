#!/bin/sh
set -eu
unset LC_ALL 2>/dev/null || true

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VM_DIR="${VM_DIR:-$PROJECT_DIR/.vm/debian}"
SSH_PORT="${SSH_PORT:-2222}"
VM_USER="${VM_USER:-mtpdev}"
SSH_KEY="${SSH_KEY:-$VM_DIR/id_ed25519}"
KNOWN_HOST_ENTRY="[127.0.0.1]:$SSH_PORT"
DAEMON_NAME="${DAEMON_NAME:-mtp-dev}"
EXPR="${EXPR:-${1:-}}"

if [ -z "$EXPR" ]; then
    echo "Usage: make vm-eval EXPR='(mtp-devices)'"
    exit 1
fi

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

exec ssh \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile="$VM_DIR/known_hosts" \
    -o IdentitiesOnly=yes \
    -i "$SSH_KEY" \
    -p "$SSH_PORT" \
    "${USER_CHOSEN}@127.0.0.1" \
    "emacsclient -s '$DAEMON_NAME' -e \"$EXPR\""
