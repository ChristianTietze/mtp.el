#!/bin/sh
set -eu

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VM_DIR="${VM_DIR:-$PROJECT_DIR/.vm/debian}"
SSH_PORT="${SSH_PORT:-2222}"
VM_USER="${VM_USER:-mtpdev}"
SSH_KEY="${SSH_KEY:-$VM_DIR/id_ed25519}"
KNOWN_HOST_ENTRY="[127.0.0.1]:$SSH_PORT"
REMOTE_PROJECT_DIR="${VM_PROJECT_DIR:-}"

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

if [ -z "$REMOTE_PROJECT_DIR" ]; then
    REMOTE_PROJECT_DIR="/home/$USER_CHOSEN/src/mtp.el"
fi

echo "== VM Doctor =="
echo "Host endpoint: 127.0.0.1:$SSH_PORT"
echo "SSH user:      $USER_CHOSEN"
echo "Project dir:   $REMOTE_PROJECT_DIR"
echo ""

ssh \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile="$VM_DIR/known_hosts" \
    -o IdentitiesOnly=yes \
    -i "$SSH_KEY" \
    -p "$SSH_PORT" \
    "${USER_CHOSEN}@127.0.0.1" \
    "set -eu
echo '-- system --'
uname -a || true
id || true

echo ''
echo '-- cloud-init --'
if command -v cloud-init >/dev/null 2>&1; then
  cloud-init status || true
else
  echo 'cloud-init not installed'
fi

echo ''
echo '-- tools --'
for c in emacs emacsclient mtp-detect mtp-files tmux; do
  if command -v \"\$c\" >/dev/null 2>&1; then
    printf 'ok   %s: %s\n' \"\$c\" \"\$(command -v \"\$c\")\"
  else
    printf 'MISS %s\n' \"\$c\"
  fi
done

echo ''
echo '-- versions --'
if command -v emacs >/dev/null 2>&1; then
  emacs --batch --eval '(princ emacs-version)' 2>/dev/null | sed 's/^/emacs-version: /'
fi

echo ''
echo '-- mtp detect (first 40 lines) --'
if command -v mtp-detect >/dev/null 2>&1; then
  timeout 20 mtp-detect 2>&1 | sed -n '1,40p' || true
else
  echo 'mtp-detect unavailable'
fi

echo ''
echo '-- emacs daemon probe --'
if command -v emacsclient >/dev/null 2>&1; then
  if emacsclient -s mtp-dev -e t >/dev/null 2>&1; then
    emacsclient -s mtp-dev -e '(if (featurep (quote mtp)) (list :emacs emacs-version :backend (and (boundp (quote mtp-backend-type)) mtp-backend-type) :devices (ignore-errors (length (mtp-devices)))) :mtp-not-loaded)' || true
  else
    echo 'mtp-dev daemon not reachable'
  fi
fi

echo ''
echo '-- recent logs --'
LOG_ROOT='$REMOTE_PROJECT_DIR/test/.run'
if [ -d \"\$LOG_ROOT\" ]; then
  find \"\$LOG_ROOT\" -type f \\( -name 'messages.log' -o -name 'stderr.log' -o -name '*backtrace*.log' \\) | sort | tail -n 8 | while read -r f; do
    echo \"--- \$f ---\"
    tail -n 40 \"\$f\" || true
  done
else
  echo \"No log directory: \$LOG_ROOT\"
fi
"
