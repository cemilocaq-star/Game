#!/usr/bin/env bash
# Competitive online test: one dedicated server and two clients (real UDP sockets on localhost, the real
# network script; only ticket redemption and the Supabase save are replaced, see tests/online/). Plays the
# start of a round-based match: freeze time, buying, a kill, the round result with money, round 2.
# Usage: tests/run_competitive_test.sh [godot-binary]   (default: godot)
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
LOG="$(mktemp -d)"
export OXENWAR_SERVER_SECRET="online-test-only-not-production"
export OXENWAR_OFFLINE=1
export COMP_TEST_PLAZA_SPAWNS=1
unset OXENWAR_TRANSPORT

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

# A joins first (red, the shooter), B second (blue, the target).
"$GODOT" --headless --path . --script tests/online/competitive_client.gd -- --role=A > "$LOG/a.log" 2>&1 &
A_PID=$!
sleep 1
"$GODOT" --headless --path . --script tests/online/competitive_client.gd -- --role=B > "$LOG/b.log" 2>&1 &
B_PID=$!
wait "$A_PID"; A_CODE=$?
wait "$B_PID"; B_CODE=$?

grep -hE "ONLINE_(NOTE|FAIL|RESULT)" "$LOG/a.log" "$LOG/b.log"
if grep -q "SCRIPT ERROR" "$LOG/server.log" "$LOG/a.log" "$LOG/b.log"; then
  echo "A script error was reported:"; grep -h "SCRIPT ERROR" -A2 "$LOG/server.log" "$LOG/a.log" "$LOG/b.log" | head -20
  exit 1
fi
if [ "$A_CODE" -ne 0 ] || [ "$B_CODE" -ne 0 ]; then
  for f in "$LOG"/*.log; do echo "----- $f (last 25 lines)"; tail -25 "$f"; done; echo "COMPETITIVE ONLINE TEST FAILED (A=$A_CODE B=$B_CODE). Logs in $LOG"; exit 1
fi
echo "COMPETITIVE ONLINE TEST PASSED"
