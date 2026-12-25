#!/usr/bin/env bash
# Stamina over the network: one dedicated server and one client (real UDP sockets on localhost, the real
# network script). The client holds forward + sprint; the snapshots must show the drain, the exhausted lock,
# the locked sprint and the return of the sprint (tests/online/stamina_client.gd).
# Usage: tests/run_stamina_online_test.sh [godot-binary]   (default: godot)
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
LOG="$(mktemp -d)"
export OXENWAR_SERVER_SECRET="online-test-only-not-production"
export OXENWAR_OFFLINE=1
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

"$GODOT" --headless --path . --script tests/online/stamina_client.gd > "$LOG/client.log" 2>&1
CODE=$?
grep -hE "ONLINE_(NOTE|FAIL|RESULT)" "$LOG/client.log"
if grep -q "SCRIPT ERROR" "$LOG/server.log" "$LOG/client.log"; then
  echo "A script error was reported:"; grep -h "SCRIPT ERROR" -A2 "$LOG/server.log" "$LOG/client.log" | head -20
  exit 1
fi
if [ "$CODE" -ne 0 ]; then
  for f in "$LOG"/*.log; do echo "----- $f (last 25 lines)"; tail -25 "$f"; done; echo "STAMINA ONLINE TEST FAILED (code=$CODE). Logs in $LOG"; exit 1
fi
echo "STAMINA ONLINE TEST PASSED"
