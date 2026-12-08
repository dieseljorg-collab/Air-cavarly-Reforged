#!/bin/sh
# Runs tests/coop_test.gd as a host and a client on this machine; fails if either does.
#   GODOT=/path/to/godot tools/coop_test.sh
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
"$GODOT" --headless --path . --script res://tests/coop_test.gd -- host > /tmp/coop_host.log 2>&1 &
HOST=$!
"$GODOT" --headless --path . --script res://tests/coop_test.gd -- client > /tmp/coop_client.log 2>&1
CLIENT=$?
wait $HOST
HOSTRC=$?
grep -E "PASS|FAIL|SCRIPT ERROR|mirrored" /tmp/coop_host.log /tmp/coop_client.log
echo "host exit $HOSTRC, client exit $CLIENT"
[ $HOSTRC -eq 0 ] && [ $CLIENT -eq 0 ]
