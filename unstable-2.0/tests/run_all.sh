#!/bin/bash
# Every check at once, about a minute (Git Bash, from unstable-2.0/):  bash tests/run_all.sh [--seed=N]
G="${GODOT:-/c/Program Files/Godot/Godot.exe}"
O="$(mktemp -d)"
i=0
for g in stands,ragdoll,wrench hands,four,shove crane,winch,blaster deck,sinking,paid gate,pressure,valve water,cart,lean haul; do
  i=$((i + 1))
  timeout 240 "$G" --headless --path . --fixed-fps 60 -s res://tests/station_test.gd -- --only=$g $1 > "$O/station$i" 2>&1 &
done
(timeout 200 "$G" --headless --path . --fixed-fps 60 -s res://tests/soak_test.gd > "$O/soak" 2>&1; echo "soak exit $? (0 is good)" >> "$O/soak") &
timeout 55 "$G" --headless --path . -s res://tests/net_test.gd -- --role=host > "$O/net_host" 2>&1 &
(sleep 2; timeout 50 "$G" --headless --path . -s res://tests/net_test.gd -- --role=client > "$O/net_client" 2>&1) &
wait
grep -h "FAIL\|checks,\|^over\|soak exit" "$O"/station* "$O/soak"
echo "network: each pair should agree"
grep -h "^\[" "$O"/net_* | sort -k2
grep -h "SCRIPT ERROR\|Parse Error\|must be normalized" "$O"/* | sort | uniq -c
echo "logs: $O"
