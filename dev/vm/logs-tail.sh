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
REMOTE_LOG_FILE="${REMOTE_LOG_FILE:-}"

if [ -n "$REMOTE_LOG_FILE" ]; then
    REMOTE_CMD="test -f '$REMOTE_LOG_FILE' && exec tail -n 200 -F '$REMOTE_LOG_FILE'"
else
    REMOTE_CMD="
if [ -f '$REMOTE_LOG_ROOT/interactive/messages.log' ]; then
  exec tail -n 200 -F '$REMOTE_LOG_ROOT/interactive/messages.log'
fi
LATEST=\$(find '$REMOTE_LOG_ROOT' -type f -name 'messages.log' 2>/dev/null | sort | tail -n 1)
if [ -n \"\$LATEST\" ]; then
  echo \"Following \$LATEST\" >&2
  exec tail -n 200 -F \"\$LATEST\"
fi
echo \"No messages.log found under $REMOTE_LOG_ROOT\" >&2
exit 1
"
fi

exec ssh \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile="$VM_DIR/known_hosts" \
    -o IdentitiesOnly=yes \
    -i "$SSH_KEY" \
    -p "$SSH_PORT" \
    -t "${USER_CHOSEN}@127.0.0.1" \
    "$REMOTE_CMD"
