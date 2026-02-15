#!/bin/sh
set -e

DAEMON="mtp-integ-$$"
CUSTOM_FILE=$(mktemp /tmp/mtp-integ-custom.XXXXXX)
EMACS="${EMACS:-emacs}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

pass=0
fail=0
skip=0

cleanup() {
    emacsclient -s "$DAEMON" -e "(kill-emacs)" 2>/dev/null || true
    rm -f "$CUSTOM_FILE"
}
trap cleanup EXIT INT TERM

echo "Starting daemon: $DAEMON"
"$EMACS" --daemon="$DAEMON" \
    --init-directory="$PROJECT_DIR/dev" \
    --eval "(setq custom-file \"$CUSTOM_FILE\")" \
    --eval "(load custom-file t)" \
    --eval "(setq mtp-known-devices nil)" \
    --eval "(add-to-list 'load-path \"$PROJECT_DIR/lisp\")" \
    --eval "(add-to-list 'load-path \"$PROJECT_DIR/test\")" \
    --eval "(require 'mtp-integ)" \
    2>/dev/null

run_test() {
    name="$1"
    fn="$2"
    result=$(emacsclient -s "$DAEMON" -e "(mtp-integ-run-test #'$fn)")
    if [ "$result" = "t" ]; then
        echo "  PASS  $name"
        pass=$((pass + 1))
    else
        echo "  FAIL  $name: $result"
        fail=$((fail + 1))
    fi
}

run_device_test() {
    name="$1"
    fn="$2"
    serial="$3"
    has_expect=$(emacsclient -s "$DAEMON" -e "(if (mtp-integ-load-device-expect \"$serial\") t nil)")
    if [ "$has_expect" = "nil" ]; then
        echo "  SKIP  $name (no expectation file for $serial)"
        skip=$((skip + 1))
        return
    fi
    result=$(emacsclient -s "$DAEMON" -e "(mtp-integ-run-test (lambda () (let ((dev (car (mtp-devices))) (expect (mtp-integ-load-device-expect \"$serial\"))) ($fn dev expect))))")
    if [ "$result" = "t" ]; then
        echo "  PASS  $name"
        pass=$((pass + 1))
    else
        echo "  FAIL  $name: $result"
        fail=$((fail + 1))
    fi
}

has_device=$(emacsclient -s "$DAEMON" -e "(mtp-integ-device-available-p)")
if [ "$has_device" = "nil" ]; then
    echo "SKIP: No MTP device connected"
    exit 0
fi

echo ""
echo "=== Generic tests ==="
run_test "detect" "mtp-integ-test-detect"
run_test "list-devices-buffer" "mtp-integ-test-list-devices-buffer"
run_test "list-devices-entry" "mtp-integ-test-list-devices-entry"
run_test "browse-dired" "mtp-integ-test-browse-dired"
run_test "dired-has-entries" "mtp-integ-test-dired-has-entries"

serial=$(emacsclient -s "$DAEMON" -e "(plist-get (car (mtp-devices)) :serial)" | tr -d '"')

echo ""
echo "=== Device-specific tests (serial: $serial) ==="
run_device_test "expect-model" "mtp-integ-test-expect-model" "$serial"
run_device_test "expect-dirs" "mtp-integ-test-expect-dirs" "$serial"

echo ""
echo "=== Summary ==="
total=$((pass + fail + skip))
echo "$total tests: $pass passed, $fail failed, $skip skipped"

if [ "$fail" -gt 0 ]; then
    exit 1
fi
