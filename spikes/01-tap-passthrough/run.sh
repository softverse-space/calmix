#!/bin/zsh
# Runs the spike as its own app. The log goes to build/spike.log.
# Examples:
#   ./run.sh --seconds 20               passthrough for 20 s
#   ./run.sh --bass 9                   +9 dB low shelf at 100 Hz (easy to hear)
#   ./run.sh --exclude com.microsoft.teams2
# Toggle bypass: pkill -USR1 CalmixSpike1   Quit: pkill CalmixSpike1   Crash test: pkill -9 CalmixSpike1
set -euo pipefail
cd "$(dirname "$0")"
LOG="$PWD/build/spike.log"
: > "$LOG"
# Ctrl+C stops the log and the spike.
trap 'pkill -INT CalmixSpike1 2>/dev/null; sleep 0.3; exit 0' INT TERM
open -n -W --stdout "$LOG" --stderr "$LOG" build/CalmixSpike1.app --args "$@" &
sleep 1
tail -f "$LOG"
