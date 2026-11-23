#!/usr/bin/env bash
set -euo pipefail
PREFIX=$1
COMFY=$2
LOG=$(mktemp)
PID=''
# shellcheck disable=SC2329
cleanup() {
  if [[ -n "$PID" ]]; then kill "$PID" 2>/dev/null || true; wait "$PID" 2>/dev/null || true; fi
  rm -f "$LOG"
}
trap cleanup EXIT
cd "$COMFY"
"$PREFIX/bin/python" -u main.py --cpu --enable-manager --disable-auto-launch --listen 127.0.0.1 --port 18188 > "$LOG" 2>&1 &
PID=$!
for ((i=0; i<120; i++)); do
  if ! kill -0 "$PID" 2>/dev/null; then cat "$LOG"; exit 1; fi
  if "$PREFIX/bin/python" -c 'import urllib.request; urllib.request.build_opener(urllib.request.ProxyHandler({})).open("http://127.0.0.1:18188/system_stats", timeout=2).read()' 2>/dev/null; then
    echo 'CPU startup HTTP check passed'
    exit 0
  fi
  sleep 2
done
cat "$LOG"
echo 'CPU startup timed out' >&2
exit 1
