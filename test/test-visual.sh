#!/bin/sh
set -e

EMACS="${EMACS:-emacs}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DAEMON="mtp-visual-$$"
SESSION="mtp-visual-$$"
RUN_DIR="$PROJECT_DIR/test/.run/mtp-visual-$$"
STDERR_LOG="$RUN_DIR/stderr.log"

pass=0
fail=0
skip=0
frame_num=0

if ! command -v tmux >/dev/null 2>&1; then
    echo "SKIP: tmux not installed"
    exit 0
fi

mkdir -p "$RUN_DIR/frames"

cat > "$RUN_DIR/visual-init.el" <<ELISP
(setq custom-file "$RUN_DIR/custom.el")
(load custom-file t)
(setq mtp-known-devices nil)
(add-to-list 'load-path "$PROJECT_DIR/lisp")
(require 'mtp)

(setq server-name "$DAEMON")
(server-start)

(setq debug-on-error t)
(setq tramp-verbose 6)
(setq backtrace-on-redisplay-error t)

(defvar mtp-visual--log-file "$RUN_DIR/messages.log")
(defvar mtp-visual--run-dir "$RUN_DIR")

(advice-add 'message :after
  (lambda (fmt &rest args)
    (when fmt
      (let ((msg (apply #'format-message fmt args))
            (ts (format-time-string "%H:%M:%S.%3N")))
        (write-region (concat "[" ts "] " msg "\n")
                      nil mtp-visual--log-file t 'silent)))))

(defun mtp-visual--dump-debug-buffers ()
  (dolist (buf (buffer-list))
    (let ((name (buffer-name buf)))
      (cond
       ((string-prefix-p "*tramp/" name)
        (with-current-buffer buf
          (write-region (point-min) (point-max)
                        (expand-file-name "tramp-debug.log" mtp-visual--run-dir)
                        t 'silent)))
       ((string-equal name "*Backtrace*")
        (with-current-buffer buf
          (write-region (point-min) (point-max)
                        (expand-file-name "backtrace.log" mtp-visual--run-dir)
                        nil 'silent)))
       ((string-equal name "*Messages*")
        (with-current-buffer buf
          (write-region (point-min) (point-max)
                        (expand-file-name "messages-buffer.txt" mtp-visual--run-dir)
                        nil 'silent)))))))
ELISP

dump_debug_buffers() {
    emacsclient -s "$DAEMON" -e "(mtp-visual--dump-debug-buffers)" 2>/dev/null || true
}

cleanup() {
    dump_debug_buffers
    emacsclient -s "$DAEMON" -e "(kill-emacs)" 2>/dev/null || true
    tmux kill-session -t "$SESSION" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "Starting tmux session: $SESSION"
echo "Run directory: $RUN_DIR"
echo ""
echo "  tail -f $RUN_DIR/messages.log"
echo ""
tmux new-session -d -s "$SESSION" -x 80 -y 24 \
    "$EMACS -nw --init-directory=$PROJECT_DIR/dev --load $RUN_DIR/visual-init.el 2>$STDERR_LOG"

echo "Waiting for Emacs server..."
waited=0
while ! emacsclient -s "$DAEMON" -e t 2>/dev/null; do
    sleep 1
    waited=$((waited + 1))
    if [ "$waited" -ge 30 ]; then
        echo "FAIL: Emacs server did not start within 30s"
        if [ -s "$STDERR_LOG" ]; then
            echo "--- stderr ---"
            cat "$STDERR_LOG"
        fi
        exit 1
    fi
done
echo "Server ready (${waited}s)"

has_device=$(emacsclient -s "$DAEMON" -e "(if (mtp-devices) t nil)")
if [ "$has_device" = "nil" ]; then
    echo "SKIP: No MTP device connected"
    exit 0
fi

device_model=$(emacsclient -s "$DAEMON" -e "(plist-get (car (mtp-devices)) :model)" | tr -d '"')
device_name=$(emacsclient -s "$DAEMON" -e "(or (plist-get (car (mtp-devices)) :name) (plist-get (car (mtp-devices)) :model))" | tr -d '"')
echo "Device: $device_model (host: $device_name)"

backend_type=$(emacsclient -s "$DAEMON" -e "mtp-backend-type" | tr -d '"')
echo "Backend: $backend_type"

capture_frame() {
    frame_num=$((frame_num + 1))
    name="$1"
    file=$(printf "%s/frames/%03d-%s.txt" "$RUN_DIR" "$frame_num" "$name")
    tmux capture-pane -t "$SESSION" -p > "$file"
    echo "$file"
}

wait_for_content() {
    pattern="$1"
    timeout="${2:-30}"
    elapsed=0
    while [ "$elapsed" -lt "$timeout" ]; do
        if tmux capture-pane -t "$SESSION" -p 2>/dev/null | grep -qF "$pattern"; then
            return 0
        fi
        sleep 1
        elapsed=$((elapsed + 1))
    done
    return 1
}

emacs_alive() {
    emacsclient -s "$DAEMON" -e t 2>/dev/null | grep -q "^t$"
}

assert_contains() {
    file="$1"
    pattern="$2"
    if grep -qF "$pattern" "$file"; then
        return 0
    fi
    return 1
}

run_visual_test() {
    name="$1"
    shift
    if ! emacs_alive; then
        echo "  FAIL  $name (Emacs crashed — see $RUN_DIR/stderr.log)"
        fail=$((fail + 1))
        return
    fi
    if "$@"; then
        echo "  PASS  $name"
        pass=$((pass + 1))
    else
        echo "  FAIL  $name"
        fail=$((fail + 1))
        dump_debug_buffers
        capture_frame "fail-$name"
    fi
}

test_device_list_visual() {
    tmux send-keys -t "$SESSION" M-x
    tmux send-keys -t "$SESSION" -l "mtp-list-devices"
    tmux send-keys -t "$SESSION" Enter
    if ! wait_for_content "$device_model"; then
        echo "    Timed out waiting for device list"
        capture_frame "device-list-timeout"
        return 1
    fi
    frame=$(capture_frame "device-list")
    assert_contains "$frame" "$device_model" && assert_contains "$frame" "MTP-Devices"
}

test_browse_dired_visual() {
    tmux send-keys -t "$SESSION" Enter
    if ! wait_for_content "Dired" 45; then
        echo "    Timed out waiting for dired"
        capture_frame "dired-timeout"
        return 1
    fi
    frame=$(capture_frame "dired-root")
    assert_contains "$frame" "/mtp:" && assert_contains "$frame" "Dired" && assert_contains "$frame" "drw"
}

test_modeline_device_name() {
    frame=$(capture_frame "modeline-check")
    assert_contains "$frame" "$device_model"
}

test_root_only_directories() {
    frame=$(capture_frame "root-dirs-check")
    if grep -E '^\s+-rw' "$frame"; then
        echo "    Found regular file entries in root listing"
        return 1
    fi
    if ! grep -qE '^\s+drw' "$frame"; then
        echo "    No directory entries found in root listing"
        return 1
    fi
    dir_count=$(grep -cE '^\s+drw' "$frame" || echo 0)
    expected_count=$(emacsclient -s "$DAEMON" -e \
        "(length (directory-files \"/mtp:$device_name:/\" nil \"^[^.]\" t))" 2>/dev/null | tr -d '"')
    if [ -n "$expected_count" ] && [ "$dir_count" != "$expected_count" ]; then
        echo "    Dired shows $dir_count entries, module reports $expected_count"
        return 1
    fi
    return 0
}

test_messages_clean() {
    dump_debug_buffers
    if [ -f "$RUN_DIR/messages.log" ]; then
        for bad_pattern in "wrong-type-argument" "void-function" "No such file or directory" "stack overflow" "Lisp nesting exceeds" "Variable binding depth exceeds"; do
            if grep -qiF "$bad_pattern" "$RUN_DIR/messages.log"; then
                echo "    Found '$bad_pattern' in messages.log"
                return 1
            fi
        done
    fi
    return 0
}

echo ""
echo "=== Visual tests ==="
run_visual_test "device-list-visual" test_device_list_visual
run_visual_test "browse-dired-visual" test_browse_dired_visual
run_visual_test "modeline-device-name" test_modeline_device_name
run_visual_test "root-only-directories" test_root_only_directories
run_visual_test "messages-clean" test_messages_clean

echo ""
echo "=== Summary ==="
total=$((pass + fail + skip))
echo "$total tests: $pass passed, $fail failed, $skip skipped"
echo ""
echo "Run directory: $RUN_DIR"
echo "  frames/       — captured terminal snapshots"
echo "  messages.log  — timestamped message log"
echo "  stderr.log    — Emacs stderr (libmtp debug output)"
[ -f "$RUN_DIR/tramp-debug.log" ] && echo "  tramp-debug.log — tramp verbose trace"
[ -f "$RUN_DIR/backtrace.log" ] && echo "  backtrace.log — Elisp backtrace (debug-on-error)"

if [ "$fail" -gt 0 ]; then
    echo ""
    if [ -f "$RUN_DIR/backtrace.log" ]; then
        echo "--- backtrace.log (last 40 lines) ---"
        tail -40 "$RUN_DIR/backtrace.log"
    fi
    if [ -s "$STDERR_LOG" ]; then
        echo "--- stderr.log (last 20 lines) ---"
        tail -20 "$STDERR_LOG"
    fi
    exit 1
fi
