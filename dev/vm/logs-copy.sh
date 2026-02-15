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
rm -rf "$LOCAL_LOG_DIR"
mkdir -p "$LOCAL_LOG_DIR"

echo "Copying logs from VM:${REMOTE_LOG_ROOT}"
echo "Destination: $LOCAL_LOG_DIR"

copy_via_tar_stream() {
    LC_ALL=C LANG=C ssh \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile="$VM_DIR/known_hosts" \
        -o IdentitiesOnly=yes \
        -i "$SSH_KEY" \
        -p "$SSH_PORT" \
        "${USER_CHOSEN}@127.0.0.1" \
        "LC_ALL=C LANG=C test -d '$REMOTE_LOG_ROOT' && LC_ALL=C LANG=C tar -C '$REMOTE_LOG_ROOT' -cf - ." \
        2>/dev/null \
        | COPYFILE_DISABLE=1 tar -C "$LOCAL_LOG_DIR" -xf -
}

copy_via_file_list() {
    LC_ALL=C LANG=C ssh \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile="$VM_DIR/known_hosts" \
        -o IdentitiesOnly=yes \
        -i "$SSH_KEY" \
        -p "$SSH_PORT" \
        "${USER_CHOSEN}@127.0.0.1" \
        "LC_ALL=C LANG=C test -d '$REMOTE_LOG_ROOT' && LC_ALL=C LANG=C find '$REMOTE_LOG_ROOT' -type f -print0" \
        2>/dev/null \
        | tr '\0' '\n' \
        | while IFS= read -r remote_file; do
            [ -n "$remote_file" ] || continue
            rel="${remote_file#$REMOTE_LOG_ROOT/}"
            rel="${rel#./}"
            dest="$LOCAL_LOG_DIR/$rel"
            mkdir -p "$(dirname "$dest")"
            LC_ALL=C LANG=C ssh \
                -o StrictHostKeyChecking=no \
                -o UserKnownHostsFile="$VM_DIR/known_hosts" \
                -o IdentitiesOnly=yes \
                -i "$SSH_KEY" \
                -p "$SSH_PORT" \
                "${USER_CHOSEN}@127.0.0.1" \
                "cat '$remote_file'" 2>/dev/null > "$dest" || true
        done
}

if ! copy_via_tar_stream; then
    echo "Primary tar stream copy failed; retrying with file-by-file fallback..."
    copy_via_file_list
fi

echo "Copied VM logs to $LOCAL_LOG_DIR"
