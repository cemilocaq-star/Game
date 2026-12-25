#!/usr/bin/env bash
# Planned-shutdown test: a real dedicated server (real UDP sockets on localhost, the real network script) with one
# client in a room. The drain request file (what server/render_entrypoint.py writes on SIGTERM) makes the server warn
# the player, refuse new rooms, publish status "draining" and quit by itself with exit code 0.
# Usage: tests/run_drain_test.sh [godot-binary]   (default: godot)
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
LOG="$(mktemp -d)"
export OXENWAR_SERVER_SECRET="drain-test-only-not-production"
export OXENWAR_OFFLINE=1
export OXENWAR_DRAIN_FILE="$LOG/drain"
export OXENWAR_STATUS_FILE="$LOG/status.json"
unset OXENWAR_TRANSPORT

# A request left over from an earlier process must be ignored (the client below would be refused otherwise).
echo 10 > "$OXENWAR_DRAIN_FILE"

"$GODOT" --headless --path . --script tests/online/online_server.gd > "$LOG/server.log" 2>&1 &
SERVER_PID=$!
cleanup() { kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; }
trap cleanup EXIT

for _ in $(seq 1 50); do
  grep -q "ONLINE_SERVER_READY" "$LOG/server.log" && break
  sleep 0.2
done
if ! grep -q "ONLINE_SERVER_READY" "$LOG/server.log"; then
  echo "Server did not start:"; cat "$LOG/server.log"; exit 1
fi

"$GODOT" --headless --path . --script tests/online/drain_client.gd > "$LOG/client.log" 2>&1
CLIENT_CODE=$?

# The server has quit by itself (exit code 0) or is about to; do not kill it before it has.
SERVER_CODE=99
for _ in $(seq 1 50); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    wait "$SERVER_PID"; SERVER_CODE=$?
    break
  fi
  sleep 0.2
done

grep -hE "ONLINE_(NOTE|FAIL|RESULT)" "$LOG/client.log"
grep -h "OxenWar server drain" "$LOG/server.log"
if grep -q "SCRIPT ERROR" "$LOG/server.log" "$LOG/client.log"; then
  echo "A script error was reported:"; grep -h "SCRIPT ERROR" -A2 "$LOG/server.log" "$LOG/client.log" | head -20
  exit 1
fi
if [ "$SERVER_CODE" -ne 0 ]; then
  echo "DRAIN TEST FAILED: the server did not quit by itself with exit code 0 (code $SERVER_CODE). Logs in $LOG"; exit 1
fi
if ! grep -q "OxenWar server drained, quitting" "$LOG/server.log"; then
  echo "DRAIN TEST FAILED: the server log has no 'drained, quitting' line. Logs in $LOG"; exit 1
fi
if [ "$CLIENT_CODE" -ne 0 ]; then
  for f in "$LOG"/*.log; do echo "----- $f (last 25 lines)"; tail -25 "$f"; done; echo "DRAIN TEST FAILED (client=$CLIENT_CODE). Logs in $LOG"; exit 1
fi
echo "DRAIN TEST PASSED"
