#!/usr/bin/env bash
# Network-conditions test: runs an existing online scenario with every client packet going through the UDP
# impairment proxy (tests/net_proxy.py): delay, jitter (packets overtake each other), loss, optional blackout.
# This is emulation on localhost, NOT a measurement of a real mobile network or a device.
# Usage: tests/run_netcond_test.sh <godot-binary> <profile> <scenario>
#   profile : lan | mobile4g | badwifi | rural | blackout
#   scenario: online | competitive | prematch | stamina | reconnect
set -u
GODOT="${1:?godot binary}"
PROFILE="${2:?profile: lan|mobile4g|badwifi|rural|blackout}"
SCENARIO="${3:?scenario: online|competitive|prematch|stamina|reconnect}"
cd "$(dirname "$0")/.."
GODOT="$(realpath "$GODOT")"
LOG="$(mktemp -d)"
PROXY_PORT=2457

case "$PROFILE" in
  lan)      ARGS="--delay-ms 0  --jitter-ms 0  --loss 0" ;;
  mobile4g) ARGS="--delay-ms 40 --jitter-ms 15 --loss 0.01" ;;
  badwifi)  ARGS="--delay-ms 70 --jitter-ms 40 --loss 0.04 --burst" ;;
  rural)    ARGS="--delay-ms 120 --jitter-ms 50 --loss 0.06" ;;
  blackout) ARGS="--delay-ms 40 --jitter-ms 15 --loss 0.01 --blackout-start 6 --blackout-ms 2000" ;;
  *) echo "unknown profile $PROFILE"; exit 2 ;;
esac
case "$SCENARIO" in
  online)      RUN=(bash tests/run_online_test.sh "$GODOT") ;;
  competitive) RUN=(bash tests/run_competitive_test.sh "$GODOT") ;;
  prematch)    RUN=(bash tests/run_prematch_test.sh "$GODOT") ;;
  stamina)     RUN=(bash tests/run_stamina_online_test.sh "$GODOT") ;;
  reconnect)   RUN=(bash tests/run_reconnect_test.sh "$GODOT" "$LOG/reconnect") ;;
  *) echo "unknown scenario $SCENARIO"; exit 2 ;;
esac

# shellcheck disable=SC2086
python3 tests/net_proxy.py --listen "$PROXY_PORT" --server 127.0.0.1:2456 $ARGS --seed 7 --stats "$LOG/proxy.json" > "$LOG/proxy.log" 2>&1 &
PROXY_PID=$!
cleanup() { kill "$PROXY_PID" 2>/dev/null; wait "$PROXY_PID" 2>/dev/null; }
trap cleanup EXIT
for _ in $(seq 1 25); do
  grep -q "NET_PROXY listening" "$LOG/proxy.log" && break
  sleep 0.2
done
grep -q "NET_PROXY listening" "$LOG/proxy.log" || { echo "proxy did not start:"; cat "$LOG/proxy.log"; exit 1; }

# How far apart two players may see the same server event (pre-match countdown): about one round trip.
case "$PROFILE" in
  badwifi) export PREMATCH_SYNC_TOLERANCE_MS=450 ;;
  rural|blackout) export PREMATCH_SYNC_TOLERANCE_MS=750 ;;
esac
export OXENWAR_TEST_HOST="127.0.0.1:$PROXY_PORT"
"${RUN[@]}" > "$LOG/scenario.log" 2>&1
CODE=$?

kill -TERM "$PROXY_PID" 2>/dev/null; wait "$PROXY_PID" 2>/dev/null
trap - EXIT
grep -hE "ONLINE_(NOTE|FAIL|RESULT)|PASSED|FAILED|SCRIPT ERROR" "$LOG/scenario.log" | tail -25
echo "NETCOND $SCENARIO via $PROFILE: $(grep NET_PROXY_STATS "$LOG/proxy.log" | sed 's/NET_PROXY_STATS //')"
if [ "$CODE" -ne 0 ]; then
  echo "NETCOND FAILED ($SCENARIO via $PROFILE, exit $CODE). Logs in $LOG"; exit 1
fi
echo "NETCOND PASSED ($SCENARIO via $PROFILE)"
