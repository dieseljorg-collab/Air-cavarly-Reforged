#!/bin/sh
# Runs tests/coop_crew_test.gd as a host and a client on this machine, in each of its three ways
# (side by side, each on its own port); fails if any of them does.
#   GODOT=/path/to/godot tools/coop_crew_test.sh [door|sight|host ...]
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
[ $# -gt 0 ] || set -- door sight host
PIDS=
for way in "$@"; do
	for role in host client; do
		"$GODOT" --headless --path . --script res://tests/coop_crew_test.gd -- $role $way > "/tmp/crew_${way}_$role.log" 2>&1 &
		PIDS="$PIDS $!"
	done
done
RC=0
for p in $PIDS; do wait "$p" || RC=1; done
for way in "$@"; do
	grep -hE "PASS|FAIL|SCRIPT ERROR| ammo " "/tmp/crew_${way}_host.log" "/tmp/crew_${way}_client.log"
done
echo "exit $RC"
exit $RC
