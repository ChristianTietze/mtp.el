#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run as root: sudo dev/vm/provision-debian.sh"
    exit 1
fi

TARGET_USER="${SUDO_USER:-${TARGET_USER:-}}"

export DEBIAN_FRONTEND=noninteractive

if [ ! -f /etc/apt/sources.list.d/bookworm-backports.list ]; then
    echo "deb http://deb.debian.org/debian bookworm-backports main" > /etc/apt/sources.list.d/bookworm-backports.list
fi
apt-get update
apt-get install -y \
    build-essential \
    git \
    libmtp-dev \
    libmtp-runtime \
    mtp-tools \
    pkg-config \
    tmux \
    usbutils

NOX_CANDIDATE="$(apt-cache policy emacs-nox | awk '$1 == "Candidate:" {print $2; exit}')"
NOX_MAJOR="$(printf '%s' "$NOX_CANDIDATE" | sed -E 's/^([0-9]+:)?([0-9]+).*/\2/')"
EMACS_PKG="emacs"
if [ -n "$NOX_CANDIDATE" ] && [ "$NOX_CANDIDATE" != "(none)" ] && [ -n "$NOX_MAJOR" ] && [ "$NOX_MAJOR" -ge 30 ]; then
    EMACS_PKG="emacs-nox"
fi

apt-get install -y -t bookworm-backports "$EMACS_PKG" || apt-get install -y "$EMACS_PKG"

if [ -n "$TARGET_USER" ]; then
    usermod -aG plugdev "$TARGET_USER" || true
    usermod -aG dialout "$TARGET_USER" || true
fi

echo ""
EMACS_VER="$(emacs --batch --eval '(princ emacs-version)' 2>/dev/null || true)"
if [ -z "$EMACS_VER" ]; then
    echo "WARNING: Could not determine Emacs version."
elif [ "$(printf '%s\n%s\n' "29.2" "$EMACS_VER" | sort -V | head -n1)" != "29.2" ]; then
    echo "WARNING: Emacs version is $EMACS_VER (< 29.2)."
else
    echo "Provisioning complete (Emacs $EMACS_VER)."
fi
if [ -n "$TARGET_USER" ]; then
    echo "User '$TARGET_USER' added to plugdev/dialout (log out/in to apply)."
fi
