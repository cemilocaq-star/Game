#!/usr/bin/env bash
# Warm-up / countdown online test: one dedicated server with the pre-match on, two clients that play through
# warm-up, countdown and match start, and a third that joins the running match (real UDP sockets on localhost;
# only ticket redemption and the Supabase save are replaced, see tests/online/).
# Usage: tests/run_prematch_test.sh [godot-binary]   (default: godot)
set -u
GODOT="${1:-godot}"
cd "$(dirname "$0")/.."
LOG="$(mktemp -d)"
export OXENWAR_SERVER_SECRET="online-test-only-not-production"
export OXENWAR_OFFLINE=1
export TEST_PREMATCH=1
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

"$GODOT" --headless --path . --script tests/online/prematch_client.gd -- --role=A > "$LOG/a.log" 2>&1 &
A_PID=$!
sleep 1
"$GODOT" --headless --path . --script tests/online/prematch_client.gd -- --role=B > "$LOG/b.log" 2>&1 &
B_PID=$!
for _ in $(seq 1 200); do
  grep -q "OXENWAR_MATCH_START" "$LOG/server.log" && break
  sleep 0.2
done
sleep 3
"$GODOT" --headless --path . --script tests/online/prematch_client.gd -- --role=C > "$LOG/c.log" 2>&1 &
C_PID=$!
wait "$C_PID"; C_CODE=$?
wait "$A_PID"; A_CODE=$?
wait "$B_PID"; B_CODE=$?

grep -hE "ONLINE_(FAIL|RESULT|TIME)" "$LOG/a.log" "$LOG/b.log" "$LOG/c.log"
grep -h "OXENWAR_MATCH_START" "$LOG/server.log"
if grep -q "SCRIPT ERROR" "$LOG/server.log" "$LOG/a.log" "$LOG/b.log" "$LOG/c.log"; then
  echo "A script error was reported:"; grep -h "SCRIPT ERROR" -A2 "$LOG/server.log" "$LOG/a.log" "$LOG/b.log" "$LOG/c.log" | head -20
  exit 1
fi
if [ "$A_CODE" -ne 0 ] || [ "$B_CODE" -ne 0 ] || [ "$C_CODE" -ne 0 ]; then
  for f in "$LOG"/*.log; do echo "----- $f (last 25 lines)"; tail -25 "$f"; done; echo "PREMATCH ONLINE TEST FAILED (A=$A_CODE B=$B_CODE C=$C_CODE). Logs in $LOG"; exit 1
fi
# Both clients must see the countdown and the start at the same moment (same machine, same clock).
SPREAD="$(grep -h "ONLINE_TIME" "$LOG/a.log" "$LOG/b.log" | awk '{split($3,c,"="); split($4,l,"="); if (NR==1) {c1=c[2]; l1=l[2]} else {dc=c[2]-c1; dl=l[2]-l1}} END {if (dc<0) dc=-dc; if (dl<0) dl=-dl; printf "%d %d", dc*1000, dl*1000}')"
read -r COUNT_MS LIVE_MS <<< "$SPREAD"
echo "Countdown seen ${COUNT_MS} ms apart, match start ${LIVE_MS} ms apart"
# On the same machine and clock the spread is a few ms. Through a bad network (tests/run_netcond_test.sh)
# the countdown message needs a resend after a lost packet, so the profiles allow a spread of about one RTT.
TOLERANCE="${PREMATCH_SYNC_TOLERANCE_MS:-250}"
if [ "$COUNT_MS" -gt "$TOLERANCE" ] || [ "$LIVE_MS" -gt "$TOLERANCE" ]; then
  echo "PREMATCH ONLINE TEST FAILED: the clients are not in step"; exit 1
fi
echo "PREMATCH ONLINE TEST PASSED"
