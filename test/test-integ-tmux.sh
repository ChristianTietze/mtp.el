#!/bin/sh
set -eu

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RUN_DIR="$PROJECT_DIR/test/.run/integ-tmux-$(date +%Y%m%d-%H%M%S)"
SESSION="mtp-integ-$(date +%s)"

if ! command -v tmux >/dev/null 2>&1; then
    echo "SKIP: tmux not installed"
    exit 0
fi

mkdir -p "$RUN_DIR"
LOG_FILE="$RUN_DIR/test-integ.log"

cleanup() {
    tmux kill-session -t "$SESSION" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

tmux new-session -d -s "$SESSION" \
    "cd '$PROJECT_DIR' && sh test/test-integ.sh 2>&1 | tee '$LOG_FILE'"

echo "Running integration tests in tmux session: $SESSION"
echo "Logs: $LOG_FILE"
echo "Attach: tmux attach -t $SESSION"

while tmux has-session -t "$SESSION" 2>/dev/null; do
    sleep 1
done

if grep -q "^  FAIL  " "$LOG_FILE"; then
    echo "Integration tests failed (see $LOG_FILE)"
    exit 1
fi

echo "Integration tests completed (see $LOG_FILE)"
