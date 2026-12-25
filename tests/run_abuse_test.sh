#!/usr/bin/env bash
# Abuse and limits test: real server (short limits) and misbehaving clients over UDP on localhost.
# Phase 1: sign-in guards and rate limits.  Phase 2: the room cap (ABUSE_MAX_ROOMS=2).
# Usage: tests/run_abuse_test.sh <godot-binary> [output-dir]
set -u
GODOT=$(command -v "$1" || realpath "$1")
OUT=$(realpath -m "${2:-$(mktemp -d)}")
mkdir -p "$OUT"
cd "$(dirname "$0")/.."
export OXENWAR_SERVER_SECRET="abuse-test-only-not-production"
export OXENWAR_OFFLINE=1
unset OXENWAR_TRANSPORT
status=0

start_server() {
  "$GODOT" --headless --path . --script tests/online/abuse_server.gd > "$OUT/$1.log" 2>&1 &
  SERVER_PID=$!
  for _ in $(seq 1 60); do
    grep -q ONLINE_SERVER_READY "$OUT/$1.log" && return 0
    sleep 0.2
  done
  echo "server did not start"; cat "$OUT/$1.log"; return 1
}
stop_server() { kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; sleep 0.5; }
run_client() { # role log
  timeout 70 "$GODOT" --headless --path . --script tests/online/abuse_client.gd -- --role="$1" > "$OUT/$2.log" 2>&1
}

start_server server_guards || exit 1
run_client guards guards || status=1
stop_server

ABUSE_MAX_ROOMS=2 start_server server_cap || exit 1
run_client fill1 fill1 & F1=$!
sleep 1.5
run_client fill2 fill2 & F2=$!
sleep 2.5
run_client over over || status=1
wait $F1 || status=1
wait $F2 || status=1
stop_server
ABUSE_MAX_ROOMS=1 start_server server_solo || exit 1
run_client solo solo || status=1
stop_server

start_server server_reports || exit 1
run_client rtarget rtarget & RT=$!
sleep 1.5
run_client reporter reporter || status=1
wait $RT || status=1
grep -h "OXENWAR_REPORT" "$OUT"/server_reports.log | head -3
grep -q "OXENWAR_REPORT" "$OUT"/server_reports.log || { echo "the server did not log the accepted report"; status=1; }
[ "$(grep -c OXENWAR_REPORT "$OUT"/server_reports.log)" -eq 1 ] || { echo "expected exactly one logged report"; status=1; }
stop_server

ABUSE_ROUND_SECONDS=6 ABUSE_VOTE_SECONDS=5 start_server server_vote || exit 1
run_client votea votea & VA=$!
sleep 1.0
run_client voteb voteb || status=1
wait $VA || status=1
grep -h "OXENWAR_ROUND_START" "$OUT"/server_vote.log | head -3
grep -q "OXENWAR_ROUND_START.*round=2" "$OUT"/server_vote.log || { echo "the server did not start round 2"; status=1; }
stop_server

start_server server_skins || exit 1
run_client skinner skinner & SK=$!
sleep 1.5
run_client watcher watcher || status=1
wait $SK || status=1
stop_server

grep -hE "ONLINE_(NOTE|FAIL|RESULT)" "$OUT"/guards.log "$OUT"/fill1.log "$OUT"/fill2.log "$OUT"/over.log "$OUT"/solo.log "$OUT"/rtarget.log "$OUT"/reporter.log "$OUT"/skinner.log "$OUT"/watcher.log "$OUT"/votea.log "$OUT"/voteb.log
if grep -q "SCRIPT ERROR" "$OUT"/*.log; then
  echo "A script error was reported:"; grep -h "SCRIPT ERROR" -A2 "$OUT"/*.log | head -20; status=1
fi
[ "$status" -eq 0 ] && echo "ABUSE TEST PASSED" || echo "ABUSE TEST FAILED. Logs in $OUT"
exit $status
