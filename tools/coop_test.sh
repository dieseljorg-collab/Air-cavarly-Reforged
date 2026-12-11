#!/bin/sh
# Runs tests/coop_test.gd as a host and a client on this machine; fails if either does.
#   GODOT=/path/to/godot tools/coop_test.sh          (Wi-Fi mode: ENet on localhost)
#   GODOT=/path/to/godot tools/coop_test.sh relay    (internet mode: through a local relay
#                                                      server, relay/node_server.js; needs node
#                                                      and `npm install` in relay/ once)
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
MODE=${1:-}
RELAY=
if [ "$MODE" = relay ]; then
	rm -f /tmp/aa_coop_code.txt
	node relay/node_server.js 8799 > /tmp/coop_relay.log 2>&1 &
	RELAY=$!
	export AA_RELAY_URL=ws://127.0.0.1:8799
	sleep 1
fi
"$GODOT" --headless --path . --script res://tests/coop_test.gd -- host $MODE > /tmp/coop_host.log 2>&1 &
HOST=$!
"$GODOT" --headless --path . --script res://tests/coop_test.gd -- client $MODE > /tmp/coop_client.log 2>&1
CLIENT=$?
wait $HOST
HOSTRC=$?
[ -n "$RELAY" ] && kill $RELAY
grep -E "PASS|FAIL|SCRIPT ERROR|mirrored|refusal" /tmp/coop_host.log /tmp/coop_client.log
echo "host exit $HOSTRC, client exit $CLIENT"
[ $HOSTRC -eq 0 ] && [ $CLIENT -eq 0 ]
