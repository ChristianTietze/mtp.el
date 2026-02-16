#!/bin/sh
set -eu
unset LC_ALL 2>/dev/null || true

PROJECT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
VM_DIR="${VM_DIR:-$PROJECT_DIR/.vm/debian}"
VM_USER="${VM_USER:-mtpdev}"
VM_NAME="${VM_NAME:-mtp-dev-vm}"
VM_PROJECT_DIR="${VM_PROJECT_DIR:-/home/$VM_USER/src/mtp.el}"
SSH_PORT="${SSH_PORT:-2222}"
MEMORY_MB="${MEMORY_MB:-4096}"
SMP_CPUS="${SMP_CPUS:-4}"
DISK_SIZE="${DISK_SIZE:-40G}"
USB_VID="${USB_VID:-}"
USB_PID="${USB_PID:-}"
USB_PROMPT="${USB_PROMPT:-1}"
MTP_DIR="${MTP_DIR:-}"
AUTO_APPROVE="${AUTO_APPROVE:-0}"
VM_HEADLESS="${VM_HEADLESS:-0}"
VM_ACCEL="${VM_ACCEL:-}"
PREFER_HVF="${PREFER_HVF:-0}"
SSH_WAIT_TIMEOUT="${SSH_WAIT_TIMEOUT:-900}"
SSH_AUTH_TIMEOUT="${SSH_AUTH_TIMEOUT:-300}"
BOOT_WAIT_TIMEOUT="${BOOT_WAIT_TIMEOUT:-600}"

QEMU_BIN="${QEMU_BIN:-qemu-system-x86_64}"
QEMU_IMG="${QEMU_IMG:-qemu-img}"
CURL_BIN="${CURL_BIN:-curl}"
SSH_BIN="${SSH_BIN:-ssh}"

BASE_IMAGE_URL="${BASE_IMAGE_URL:-https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-genericcloud-amd64.qcow2}"
BASE_IMAGE="$VM_DIR/base.qcow2"
DISK_IMAGE="$VM_DIR/debian.qcow2"
SEED_DIR="$VM_DIR/seed"
SEED_IMAGE="$VM_DIR/seed.iso"
SSH_KEY="$VM_DIR/id_ed25519"
QEMU_PIDFILE="$VM_DIR/qemu.pid"
QEMU_LOG="$VM_DIR/qemu.log"
SERIAL_LOG="$VM_DIR/serial.log"
MONITOR_SOCK="$VM_DIR/monitor.sock"
CANDIDATES_FILE="$VM_DIR/usb-candidates.tsv"
ACTIVE_VM_USER="$VM_USER"
ACTIVE_VM_PROJECT_DIR="$VM_PROJECT_DIR"
KNOWN_HOST_ENTRY="[127.0.0.1]:$SSH_PORT"

ssh_opts() {
    printf '%s\n' "-o" "StrictHostKeyChecking=no" \
        "-o" "UserKnownHostsFile=$VM_DIR/known_hosts" \
        "-o" "ConnectTimeout=3" \
        "-o" "BatchMode=yes" \
        "-o" "IdentitiesOnly=yes" \
        "-i" "$SSH_KEY" \
        "-p" "$SSH_PORT"
}

have_cmd() {
    command -v "$1" >/dev/null 2>&1
}

reset_known_host_entry() {
    mkdir -p "$VM_DIR"
    if have_cmd ssh-keygen; then
        ssh-keygen -R "$KNOWN_HOST_ENTRY" -f "$VM_DIR/known_hosts" >/dev/null 2>&1 || true
    fi
}

detect_accel() {
    accel_list="$("$QEMU_BIN" -accel help 2>/dev/null || true)"

    accel_available() {
        printf '%s\n' "$accel_list" | grep -Eq "(^|[[:space:]])$1($|[[:space:]])"
    }

    if [ -n "$VM_ACCEL" ]; then
        if accel_available "$VM_ACCEL"; then
            printf '%s' "$VM_ACCEL"
            return 0
        fi
        echo "Requested VM_ACCEL=$VM_ACCEL is not supported by this QEMU build." >&2
        exit 1
    fi

    case "$(uname -s)" in
        Linux)
            if [ -e /dev/kvm ] && accel_available kvm; then
                printf '%s' "kvm"
                return 0
            fi
            ;;
        Darwin)
            # Default to tcg on macOS for maximum compatibility. Some QEMU builds
            # advertise hvf but fail to initialize it at runtime.
            if [ "$PREFER_HVF" = "1" ] && accel_available hvf; then
                printf '%s' "hvf"
                return 0
            fi
            ;;
        MINGW*|MSYS*|CYGWIN*)
            if accel_available whpx; then
                printf '%s' "whpx"
                return 0
            fi
            ;;
    esac

    if accel_available tcg; then
        printf '%s' "tcg"
        return 0
    fi

    printf '%s' "tcg"
}

is_tty() {
    [ -t 0 ] && [ -t 1 ]
}

confirm_or_abort() {
    prompt="$1"
    if [ "$AUTO_APPROVE" = "1" ]; then
        return 0
    fi
    if ! is_tty; then
        echo "Non-interactive mode and AUTO_APPROVE!=1; aborting."
        echo "Re-run with AUTO_APPROVE=1 to proceed."
        exit 1
    fi
    printf "%s [y/N]: " "$prompt"
    read -r answer || true
    case "${answer:-}" in
        y|Y|yes|YES)
            return 0
            ;;
        *)
            echo "Aborted."
            exit 1
            ;;
    esac
}

show_preflight_and_confirm() {
    need_qemu_install=0
    need_seed_tools_install=0
    need_download=0
    need_disk_create=0

    if ! have_cmd "$QEMU_BIN" || ! have_cmd "$QEMU_IMG"; then
        need_qemu_install=1
    fi
    if ! have_cmd cloud-localds && ! have_cmd genisoimage && ! have_cmd mkisofs && ! have_cmd hdiutil; then
        need_seed_tools_install=1
    fi
    if [ ! -f "$BASE_IMAGE" ]; then
        need_download=1
    fi
    if [ ! -f "$DISK_IMAGE" ]; then
        need_disk_create=1
    fi

    echo "== VM Quickstart Preflight =="
    echo "VM dir: $VM_DIR"
    echo "SSH:    localhost:$SSH_PORT"
    echo "User:   $VM_USER"
    echo ""
    echo "Planned actions:"
    if [ "$need_qemu_install" -eq 1 ]; then
        echo "- Install QEMU tools (may use sudo/homebrew)"
    else
        echo "- QEMU tools already installed"
    fi
    if [ "$need_seed_tools_install" -eq 1 ]; then
        echo "- Install seed-image tool (cloud-localds/genisoimage/mkisofs)"
    else
        echo "- Seed-image tool already available"
    fi
    if [ "$need_download" -eq 1 ]; then
        echo "- Download Debian cloud image (~400 MB)"
    else
        echo "- Debian cloud image already present"
    fi
    if [ "$need_disk_create" -eq 1 ]; then
        echo "- Create VM disk overlay ($DISK_SIZE)"
    else
        echo "- VM disk overlay already present"
    fi
    echo "- Start local QEMU VM and sync repo into guest"
    echo "- Launch Emacs/tmux in guest and attach via SSH"
    echo ""

    if [ "$need_qemu_install" -eq 1 ] || [ "$need_seed_tools_install" -eq 1 ] || [ "$need_download" -eq 1 ] || [ "$need_disk_create" -eq 1 ]; then
        confirm_or_abort "Continue with these setup actions?"
    fi
}

normalize_hex4() {
    val="$(printf '%s' "$1" | tr 'A-F' 'a-f')"
    val="$(printf '%s' "$val" | sed 's/^0x//')"
    if printf '%s' "$val" | grep -Eq '^[0-9a-f]{4}$'; then
        printf '%s' "$val"
        return 0
    fi
    return 1
}

collect_mtp_detect_candidates() {
    if ! have_cmd mtp-detect; then
        return 0
    fi
    mtp-detect 2>/dev/null |
        sed -n 's/^Device [0-9][0-9]* (VID=\([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]\) and PID=\([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]\)) is a \(.*\)\.$/\1\t\2\t\3/p' |
        awk -F '\t' 'NF >= 2 {
            vid=tolower($1); pid=tolower($2); desc=$3;
            if (desc == "") desc = "MTP device";
            printf "%s\t%s\t%s\n", vid, pid, desc;
        }'
}

collect_lsusb_candidates() {
    if ! have_cmd lsusb; then
        return 0
    fi
    lsusb 2>/dev/null |
        sed -n 's/^.*ID \([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]\):\([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]\) \(.*\)$/\1\t\2\t\3/p' |
        awk -F '\t' 'NF >= 2 {
            vid=tolower($1); pid=tolower($2); desc=$3;
            if (desc == "") desc = "USB device";
            printf "%s\t%s\t%s\n", vid, pid, desc;
        }'
}

collect_usb_candidates() {
    mkdir -p "$VM_DIR"
    {
        collect_mtp_detect_candidates
        collect_lsusb_candidates
    } | awk -F '\t' 'NF >= 2 {
        key=$1 ":" $2;
        if (!(key in seen)) {
            seen[key]=1;
            desc=$3;
            if (desc == "") desc="USB device";
            printf "%s\t%s\t%s\n", $1, $2, desc;
        }
    }' > "$CANDIDATES_FILE"
}

prompt_for_usb_selection() {
    if [ -n "$USB_VID" ] && [ -n "$USB_PID" ]; then
        return 0
    fi
    if [ "$USB_PROMPT" = "0" ]; then
        return 0
    fi
    if ! is_tty; then
        return 0
    fi

    collect_usb_candidates
    count="$(wc -l < "$CANDIDATES_FILE" | tr -d ' ')"

    if [ "$count" -eq 0 ]; then
        echo "No USB candidates detected automatically."
        echo "Provide IDs explicitly, e.g.: make vm-quickstart USB_VID=2207 USB_PID=0007"
        return 0
    fi

    echo ""
    echo "Detected USB devices:"
    awk -F '\t' '{printf "  [%d] %s:%s  %s\n", NR, $1, $2, $3}' "$CANDIDATES_FILE"
    echo ""
    printf "Select a device [1-%s], Enter to skip, or type VID:PID: " "$count"
    read -r choice || true

    if [ -z "${choice:-}" ]; then
        echo "Skipping USB passthrough selection."
        return 0
    fi

    case "$choice" in
        *:*)
            raw_vid="$(printf '%s' "$choice" | cut -d: -f1)"
            raw_pid="$(printf '%s' "$choice" | cut -d: -f2)"
            ;;
        *)
            if ! printf '%s' "$choice" | grep -Eq '^[0-9]+$'; then
                echo "Invalid selection: $choice"
                exit 1
            fi
            if [ "$choice" -lt 1 ] || [ "$choice" -gt "$count" ]; then
                echo "Selection out of range: $choice"
                exit 1
            fi
            selected="$(sed -n "${choice}p" "$CANDIDATES_FILE")"
            raw_vid="$(printf '%s' "$selected" | cut -f1)"
            raw_pid="$(printf '%s' "$selected" | cut -f2)"
            ;;
    esac

    USB_VID="$(normalize_hex4 "$raw_vid" || true)"
    USB_PID="$(normalize_hex4 "$raw_pid" || true)"
    if [ -z "$USB_VID" ] || [ -z "$USB_PID" ]; then
        echo "Invalid VID/PID value. Use 4-digit hex, e.g. 2207:0007"
        exit 1
    fi
    echo "Selected USB passthrough device: $USB_VID:$USB_PID"
}

install_qemu_if_missing() {
    if have_cmd "$QEMU_BIN" && have_cmd "$QEMU_IMG"; then
        return 0
    fi

    case "$(uname -s)" in
        Darwin)
            if have_cmd brew; then
                echo "Installing QEMU via Homebrew..."
                brew install qemu
            fi
            ;;
        Linux)
            if have_cmd apt-get; then
                echo "Installing QEMU via apt..."
                sudo apt-get update
                sudo apt-get install -y qemu-system-x86 qemu-utils
            fi
            ;;
    esac

    if ! have_cmd "$QEMU_BIN" || ! have_cmd "$QEMU_IMG"; then
        echo "Missing QEMU tools. Install '$QEMU_BIN' and '$QEMU_IMG', then retry."
        exit 1
    fi
}

install_seed_tools_if_missing() {
    if have_cmd cloud-localds || have_cmd genisoimage || have_cmd mkisofs || have_cmd hdiutil; then
        return 0
    fi

    case "$(uname -s)" in
        Linux)
            if have_cmd apt-get; then
                echo "Installing cloud-image-utils..."
                sudo apt-get update
                sudo apt-get install -y cloud-image-utils
            fi
            ;;
        Darwin)
            if have_cmd brew; then
                echo "Installing cdrtools for mkisofs..."
                brew install cdrtools
            fi
            ;;
    esac
}

create_seed_iso() {
    mkdir -p "$SEED_DIR"
    INSTANCE_ID="${INSTANCE_ID:-$VM_NAME-$(date +%s)}"
    cat > "$SEED_DIR/meta-data" <<EOF
instance-id: ${INSTANCE_ID}
local-hostname: ${VM_NAME}
EOF

    SSH_PUB_KEY="$(cat "$SSH_KEY.pub")"
    cat > "$SEED_DIR/user-data" <<EOF
#cloud-config
users:
  - default
  - name: ${VM_USER}
    sudo: ALL=(ALL) NOPASSWD:ALL
    groups: sudo,plugdev,dialout
    shell: /bin/bash
    ssh_authorized_keys:
      - ${SSH_PUB_KEY}
ssh_authorized_keys:
  - ${SSH_PUB_KEY}
package_update: true
packages:
  - build-essential
  - git
  - libmtp-dev
  - libmtp-runtime
  - linux-image-amd64
  - mtp-tools
  - make
  - pkg-config
  - tmux
  - usbutils
runcmd:
  - mkdir -p /home/${VM_USER}/src
  - chown -R ${VM_USER}:${VM_USER} /home/${VM_USER}/src
  - if id -u debian >/dev/null 2>&1; then mkdir -p /home/debian/src && chown -R debian:debian /home/debian/src; fi
EOF

    rm -f "$SEED_IMAGE"
    if have_cmd cloud-localds; then
        cloud-localds "$SEED_IMAGE" "$SEED_DIR/user-data" "$SEED_DIR/meta-data"
        return 0
    fi
    if have_cmd genisoimage; then
        genisoimage -output "$SEED_IMAGE" -volid cidata -joliet -rock \
            "$SEED_DIR/user-data" "$SEED_DIR/meta-data" >/dev/null 2>&1
        return 0
    fi
    if have_cmd mkisofs; then
        mkisofs -output "$SEED_IMAGE" -volid cidata -joliet -rock \
            "$SEED_DIR/user-data" "$SEED_DIR/meta-data" >/dev/null 2>&1
        return 0
    fi
    if have_cmd hdiutil; then
        TMP_BASE="$VM_DIR/cidata"
        rm -f "$TMP_BASE.iso"
        hdiutil makehybrid -iso -joliet -default-volume-name cidata \
            -o "$TMP_BASE" "$SEED_DIR" >/dev/null
        mv "$TMP_BASE.iso" "$SEED_IMAGE"
        return 0
    fi

    echo "Could not create cloud-init seed ISO (need cloud-localds, genisoimage, mkisofs, or hdiutil)."
    exit 1
}

ensure_vm_assets() {
    mkdir -p "$VM_DIR"

    if [ ! -f "$SSH_KEY" ]; then
        ssh-keygen -q -t ed25519 -N "" -f "$SSH_KEY"
    fi

    if [ ! -f "$BASE_IMAGE" ]; then
        echo "Downloading Debian cloud image..."
        "$CURL_BIN" -L --fail --output "$BASE_IMAGE" "$BASE_IMAGE_URL"
    fi

    if [ ! -f "$DISK_IMAGE" ]; then
        cp "$BASE_IMAGE" "$DISK_IMAGE"
        "$QEMU_IMG" resize "$DISK_IMAGE" "$DISK_SIZE" >/dev/null
    fi

    create_seed_iso
}

start_vm() {
    if ssh_transport_ready; then
        echo "VM already reachable on ssh port $SSH_PORT"
        if [ -n "$USB_VID" ] && [ -n "$USB_PID" ]; then
            echo "Note: USB passthrough changes require a VM restart (run: make vm-stop)."
        fi
        return 0
    fi

    ACCEL="$(detect_accel)"
    CPU_ARG="max"
    if [ "$ACCEL" != "tcg" ]; then
        CPU_ARG="host"
    fi

    QEMU_ARGS="
        -name $VM_NAME
        -machine q35,accel=$ACCEL
        -m $MEMORY_MB
        -smp $SMP_CPUS
        -cpu $CPU_ARG
        -drive if=virtio,file=$DISK_IMAGE,format=qcow2
        -drive if=virtio,file=$SEED_IMAGE,format=raw
        -device qemu-xhci
        -netdev user,id=net0,hostfwd=tcp::$SSH_PORT-:22
        -device virtio-net-pci,netdev=net0
        -display none
        -serial file:$SERIAL_LOG
        -monitor unix:$MONITOR_SOCK,server,nowait
        -daemonize
        -pidfile $QEMU_PIDFILE
    "

    if [ -n "$MTP_DIR" ]; then
        QEMU_ARGS="$QEMU_ARGS -device usb-mtp,rootdir=$MTP_DIR,id=mtp-virtual,desc=Supernote"
        echo "Virtual MTP device enabled (rootdir=$MTP_DIR)"
    elif [ -n "$USB_VID" ] && [ -n "$USB_PID" ]; then
        QEMU_ARGS="$QEMU_ARGS -device usb-host,vendorid=0x$USB_VID,productid=0x$USB_PID"
        echo "USB passthrough enabled for $USB_VID:$USB_PID"
    fi

    : > "$QEMU_LOG"

    QEMU_ENV_PREFIX=""
    if [ "$(uname -s)" = "Darwin" ]; then
        # Mitigate macOS fork-safety crashes seen in some Homebrew/QEMU stacks.
        QEMU_ENV_PREFIX="OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES"
    fi

    # shellcheck disable=SC2086
    if ! env $QEMU_ENV_PREFIX "$QEMU_BIN" $QEMU_ARGS >>"$QEMU_LOG" 2>&1; then
        if [ "$ACCEL" != "tcg" ]; then
            echo "QEMU failed with accel=$ACCEL, retrying with accel=tcg..."
            ACCEL="tcg"
            CPU_ARG="max"
            QEMU_ARGS="
                -name $VM_NAME
                -machine q35,accel=$ACCEL
                -m $MEMORY_MB
                -smp $SMP_CPUS
                -cpu $CPU_ARG
                -drive if=virtio,file=$DISK_IMAGE,format=qcow2
                -drive if=virtio,file=$SEED_IMAGE,format=raw
                -device qemu-xhci
                -netdev user,id=net0,hostfwd=tcp::$SSH_PORT-:22
                -device virtio-net-pci,netdev=net0
                -display none
                -serial file:$SERIAL_LOG
                -monitor unix:$MONITOR_SOCK,server,nowait
                -daemonize
                -pidfile $QEMU_PIDFILE
            "
            if [ -n "$MTP_DIR" ]; then
                QEMU_ARGS="$QEMU_ARGS -device usb-mtp,rootdir=$MTP_DIR,id=mtp-virtual,desc=Supernote"
            elif [ -n "$USB_VID" ] && [ -n "$USB_PID" ]; then
                QEMU_ARGS="$QEMU_ARGS -device usb-host,vendorid=0x$USB_VID,productid=0x$USB_PID"
            fi
            # shellcheck disable=SC2086
            env $QEMU_ENV_PREFIX "$QEMU_BIN" $QEMU_ARGS >>"$QEMU_LOG" 2>&1 || true
        fi
    fi

    if ! [ -f "$QEMU_PIDFILE" ] || ! kill -0 "$(cat "$QEMU_PIDFILE" 2>/dev/null || echo 0)" >/dev/null 2>&1; then
        echo "Failed to start QEMU."
        if [ -f "$QEMU_LOG" ]; then
            echo "--- $QEMU_LOG (last 80 lines) ---"
            tail -n 80 "$QEMU_LOG"
        fi
        echo "Hints:"
        echo "- Retry without USB passthrough first: make vm-quickstart USB_PROMPT=0 AUTO_APPROVE=1"
        echo "- Force software accel explicitly: make vm-quickstart VM_ACCEL=tcg"
        echo "- If USB is required, ensure no other MTP app holds the device."
        echo "- On some hosts, USB passthrough may require elevated permissions."
        exit 1
    fi
    echo "Started QEMU (pid $(cat "$QEMU_PIDFILE"), accel=$ACCEL)"
    reset_known_host_entry
}

ssh_transport_ready() {
    out="$("$SSH_BIN" \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile="$VM_DIR/known_hosts" \
        -o ConnectTimeout=2 \
        -o BatchMode=yes \
        -o IdentitiesOnly=yes \
        -i "$SSH_KEY" \
        -o PreferredAuthentications=none \
        -o NumberOfPasswordPrompts=0 \
        -p "$SSH_PORT" \
        "${VM_USER}@127.0.0.1" "exit" 2>&1 || true)"

    if printf '%s' "$out" | grep -qiE "Permission denied|Authentication failed"; then
        return 0
    fi
    if printf '%s' "$out" | grep -qiE "Connection refused|Operation timed out|No route to host|Connection reset"; then
        return 1
    fi
    if [ -n "$out" ]; then
        return 0
    fi
    return 1
}

print_boot_diagnostics() {
    if [ -f "$QEMU_LOG" ]; then
        echo "--- $QEMU_LOG (last 80 lines) ---"
        tail -n 80 "$QEMU_LOG"
    fi
    if [ -f "$SERIAL_LOG" ]; then
        echo "--- $SERIAL_LOG (last 120 lines) ---"
        tail -n 120 "$SERIAL_LOG"
    fi
}

boot_ready() {
    if [ ! -f "$SERIAL_LOG" ]; then
        return 1
    fi
    grep -Eq "modules:final|Started .*ssh\\.service|OpenBSD Secure Shell server|login:" "$SERIAL_LOG"
}

boot_status_line() {
    if [ ! -f "$SERIAL_LOG" ]; then
        return 0
    fi
    grep -E "cloud-init|ssh\\.service|OpenBSD Secure Shell server|login:" "$SERIAL_LOG" | tail -n 1
}

wait_for_ssh() {
    echo "Waiting for SSH transport on port $SSH_PORT..."
    i=0
    while [ "$i" -lt "$SSH_WAIT_TIMEOUT" ]; do
        if ssh_transport_ready; then
            break
        fi
        i=$((i + 1))
        sleep 1
    done
    if [ "$i" -ge "$SSH_WAIT_TIMEOUT" ]; then
        echo "Timed out waiting for SSH transport on port $SSH_PORT"
        print_boot_diagnostics
        exit 1
    fi

    echo "SSH transport is up; waiting for guest boot readiness..."
    k=0
    last_boot_line=""
    while [ "$k" -lt "$BOOT_WAIT_TIMEOUT" ]; do
        if boot_ready; then
            echo "Guest boot appears ready (ssh/cloud-init marker seen)."
            break
        fi
        line="$(boot_status_line || true)"
        if [ -n "$line" ] && [ "$line" != "$last_boot_line" ]; then
            echo "Boot status: $line"
            last_boot_line="$line"
        fi
        k=$((k + 1))
        sleep 1
    done
    if [ "$k" -ge "$BOOT_WAIT_TIMEOUT" ]; then
        echo "Timed out waiting for boot markers in serial log; continuing to auth checks."
    fi

    echo "Waiting for key auth..."
    j=0
    while [ "$j" -lt "$SSH_AUTH_TIMEOUT" ]; do
        for user in "$VM_USER" debian ubuntu; do
            if "$SSH_BIN" $(ssh_opts) "${user}@127.0.0.1" "echo ok" >/dev/null 2>&1; then
                ACTIVE_VM_USER="$user"
                case "$VM_PROJECT_DIR" in
                    "/home/$VM_USER/"*|"/home/$VM_USER")
                        ACTIVE_VM_PROJECT_DIR="/home/$ACTIVE_VM_USER${VM_PROJECT_DIR#/home/$VM_USER}"
                        ;;
                    *)
                        ACTIVE_VM_PROJECT_DIR="$VM_PROJECT_DIR"
                        ;;
                esac
                echo "Authenticated via SSH as $ACTIVE_VM_USER"
                return 0
            fi
        done
        j=$((j + 1))
        sleep 1
    done

    echo "SSH is reachable but key auth did not succeed for users: $VM_USER, debian, ubuntu."
    echo "This usually means cloud-init user setup did not complete."
    print_boot_diagnostics
    echo "Recovery:"
    echo "- Stop and recreate VM state: make vm-stop && rm -rf .vm/debian"
    echo "- Retry: make vm-quickstart VM_ACCEL=tcg"
    exit 1
}

wait_for_cloud_init() {
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo cloud-init status --wait >/dev/null 2>&1 || true"
}

emacs_version_ok() {
    ver="$1"
    if [ -z "$ver" ]; then
        return 1
    fi
    lowest="$(printf '%s\n%s\n' "29.2" "$ver" | sort -V | head -n1)"
    [ "$lowest" = "29.2" ]
}

verify_emacs_version() {
    raw="$("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "emacs --batch --eval '(princ emacs-version)' 2>/dev/null || true")"
    ver="$(printf '%s' "$raw" | tr -d '\r' | awk 'NF{print $1; exit}')"
    if emacs_version_ok "$ver"; then
        echo "Guest Emacs version: $ver"
        return 0
    fi

    echo "Guest Emacs version is below 29.2 (detected: ${ver:-unknown})."
    echo "Trying to install/upgrade Emacs from bookworm-backports..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo sh -lc '
set -eu
echo \"deb http://deb.debian.org/debian bookworm-backports main\" >/etc/apt/sources.list.d/bookworm-backports.list
apt-get update
NOX_CAND=\$(apt-cache policy emacs-nox | awk \"\\\$1 == \\\"Candidate:\\\" {print \\\$2; exit}\")
NOX_MAJOR=\$(printf \"%s\" \"\${NOX_CAND}\" | sed -E \"s/^([0-9]+:)?([0-9]+).*/\\\2/\")
PKG=emacs
if [ -n \"\${NOX_CAND}\" ] && [ \"\${NOX_CAND}\" != \"(none)\" ] && [ -n \"\${NOX_MAJOR}\" ] && [ \"\${NOX_MAJOR}\" -ge 30 ]; then
  PKG=emacs-nox
fi
apt-get install -y -t bookworm-backports \"\${PKG}\" || apt-get install -y \"\${PKG}\"
'"

    raw="$("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "emacs --batch --eval '(princ emacs-version)' 2>/dev/null || true")"
    ver="$(printf '%s' "$raw" | tr -d '\r' | awk 'NF{print $1; exit}')"
    if ! emacs_version_ok "$ver"; then
        echo "Could not provision Emacs >= 29.2 (detected: ${ver:-unknown})."
        echo "Use a newer base image/repository, then rerun quickstart."
        exit 1
    fi
    echo "Guest Emacs version after upgrade: $ver"
}

verify_mtp_tools() {
    if "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" "command -v mtp-detect >/dev/null 2>&1"; then
        return 0
    fi

    echo "mtp-detect not found in guest; installing mtp-tools..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo sh -lc 'apt-get update && apt-get install -y mtp-tools'"

    if ! "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" "command -v mtp-detect >/dev/null 2>&1"; then
        echo "Failed to install mtp-detect (mtp-tools) in guest."
        exit 1
    fi
}

ensure_locale() {
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "locale -a 2>/dev/null | grep -q en_US.utf8 && exit 0; \
         sudo locale-gen en_US.UTF-8 >/dev/null 2>&1 || true"
}

ensure_qemu_mtp_udev() {
    if [ -z "$MTP_DIR" ]; then
        return 0
    fi
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "test -f /etc/udev/rules.d/99-qemu-mtp.rules && exit 0; \
         echo 'SUBSYSTEM==\"usb\", ATTR{idVendor}==\"46f4\", ATTR{idProduct}==\"0004\", MODE=\"0666\"' \
         | sudo tee /etc/udev/rules.d/99-qemu-mtp.rules >/dev/null && \
         sudo udevadm control --reload-rules && sudo udevadm trigger"
}

ensure_usb_kernel() {
    has_usb="$("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "test -d /lib/modules/\$(uname -r)/kernel/drivers/usb && echo yes || echo no")"
    if [ "$has_usb" = "yes" ]; then
        return 0
    fi

    echo "Cloud kernel lacks USB drivers; installing standard kernel..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo sh -lc 'apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y linux-image-amd64'"

    std_kernel="$("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "dpkg -l 'linux-image-*-amd64' 2>/dev/null | awk '/^ii.*linux-image-[0-9]/{print \$2; exit}'")"
    if [ -z "$std_kernel" ]; then
        echo "Failed to find installed standard kernel package."
        exit 1
    fi

    grub_id="$("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "grep -oP \"(?<=menuentry_id_option ')gnulinux-advanced-[^']+\" /boot/grub/grub.cfg | head -1")"
    std_ver="$(printf '%s' "$std_kernel" | sed 's/^linux-image-//')"
    std_entry="${grub_id}>gnulinux-${std_ver}-advanced-${grub_id#gnulinux-advanced-}"
    echo "Setting GRUB default: $std_entry"
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo sed -i 's/^GRUB_DEFAULT=.*/GRUB_DEFAULT=saved/' /etc/default/grub && sudo grub-set-default '$std_entry' && sudo update-grub"

    echo "Rebooting VM into standard kernel..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo reboot" >/dev/null 2>&1 || true
    sleep 5
    reset_known_host_entry
    wait_for_ssh

    has_usb="$("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "test -d /lib/modules/\$(uname -r)/kernel/drivers/usb && echo yes || echo no")"
    if [ "$has_usb" != "yes" ]; then
        echo "USB drivers still not available after kernel upgrade."
        exit 1
    fi
    echo "Rebooted into kernel with USB support: $("$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" "uname -r")"

    echo "Removing cloud kernel..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo DEBIAN_FRONTEND=noninteractive apt-get remove -y linux-image-cloud-amd64 'linux-image-*-cloud-*' && sudo update-grub" 2>&1 || true
}

reset_usb_device() {
    if [ -n "$MTP_DIR" ]; then
        return 0
    fi
    if [ -z "$USB_VID" ] || [ -z "$USB_PID" ]; then
        return 0
    fi
    if "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "mtp-detect 2>/dev/null | grep -q 'Found [1-9]'"; then
        echo "USB device detected by MTP."
        return 0
    fi
    echo "MTP device not responding; attempting usbreset $USB_VID:$USB_PID..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "sudo usbreset ${USB_VID}:${USB_PID} 2>/dev/null || true"
    sleep 2
    if "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "mtp-detect 2>/dev/null | grep -q 'Found [1-9]'"; then
        echo "USB device detected by MTP after reset."
    else
        echo "Warning: USB device still not responding after usbreset."
        echo "This is a known QEMU TCG limitation on macOS (SET_CONFIGURATION error -32)."
        echo "USB passthrough works reliably on Linux hosts with KVM acceleration."
    fi
}

sync_repo() {
    echo "Syncing repository into VM..."
    tar -C "$PROJECT_DIR" \
        --exclude=.git \
        --exclude=.vm \
        --exclude='*.elc' \
        --exclude='lisp/*.so' \
        --exclude='lisp/*.dylib' \
        -cf - . | "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "rm -rf '$ACTIVE_VM_PROJECT_DIR' && mkdir -p '$ACTIVE_VM_PROJECT_DIR' && tar -xf - -C '$ACTIVE_VM_PROJECT_DIR'"
}

start_emacs_tmux() {
    echo "Launching Emacs in VM tmux session..."
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "tmux has-session -t mtp-dev 2>/dev/null || \
         tmux new-session -d -s mtp-dev 'cd $ACTIVE_VM_PROJECT_DIR && make interactive'"

    sleep 1
    "$SSH_BIN" $(ssh_opts) "${ACTIVE_VM_USER}@127.0.0.1" \
        "tmux send-keys -t mtp-dev C-c M-x mtp-list-devices Enter"
}

attach_shell() {
    echo "Connecting to VM as $ACTIVE_VM_USER and attaching tmux (session: mtp-dev)..."
    reset_known_host_entry
    exec "$SSH_BIN" -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile="$VM_DIR/known_hosts" \
        -o IdentitiesOnly=yes \
        -i "$SSH_KEY" \
        -p "$SSH_PORT" -t "${ACTIVE_VM_USER}@127.0.0.1" "tmux attach -t mtp-dev || tmux new -s mtp-dev"
}

show_preflight_and_confirm
install_qemu_if_missing
install_seed_tools_if_missing
ensure_vm_assets
prompt_for_usb_selection
start_vm
wait_for_ssh
wait_for_cloud_init
ensure_locale
ensure_usb_kernel
verify_emacs_version
verify_mtp_tools
ensure_qemu_mtp_udev
reset_usb_device
sync_repo
start_emacs_tmux
if [ "$VM_HEADLESS" = "1" ]; then
    echo "VM ready (headless mode). Use 'make vm-ssh' to attach."
else
    attach_shell
fi
