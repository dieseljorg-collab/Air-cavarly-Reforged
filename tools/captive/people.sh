#!/bin/sh
# All the people at once, four at a time: tools/captive/people.sh <python with bpy> <out.glb>
T=$(mktemp -d); D=$(dirname "$0")
for p in Officer_Head Officer_Body "Officer_Up Officer_Lo Officer_HandL" "Officer_HandR Guard_Hand Guard_Up" Guard_Head Guard_Body "You_Lo Guard_Lo" "You_Hand Eye"; do
  echo "BLEND=$T/$(echo $p | tr ' ' '_').blend $1 $D/build_people.py $T/x.$(echo $p | tr ' ' '_').glb $p"
done | xargs -P 4 -I{} sh -c '{} >/dev/null 2>&1'
BLEND=$T/all.blend $1 "$D/build_people.py" "$2" $T/*_*.blend 2>&1 | grep -i error
cp $T/all.blend /tmp/people.blend; ls $T | wc -l
