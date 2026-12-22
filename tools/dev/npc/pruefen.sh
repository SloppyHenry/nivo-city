#!/usr/bin/env bash
# Targeted checks for people and traffic: library, import, affected unit tests, window run.
cd "$(dirname "$0")/../../.."
mkdir -p .tmp
if ! tools/native_build.sh ${CHECK:-} >.tmp/native_build.txt 2>&1; then
	grep -vE "^test .* ok$" .tmp/native_build.txt | tail -50
	echo "native build FAILED"
	exit 1
fi
timeout 400 godot --headless --path . --import >/dev/null 2>&1
rm -rf .tmp/npc
mkdir -p .tmp/npc
run() { timeout 280 godot --headless --path . -s res://tests/test_runner.gd -- "nur=test_$1" >".tmp/npc/$1.log" 2>&1; }
if [ "${REF:-}" = 1 ]; then
	timeout 200 godot --headless --path . -s res://tools/dev/messung/sim_reference.gd 2>&1 | grep SIMREF
fi
export -f run
TESTS="citizen graph_sidewalks lane_sim sim_reference traffic vehicle own_car pad_binds pad_controls player_strike
	avatar_v2 avatar_jump use_key_after_car shop idle_gestures home_use flat_home home_mood player_mode_switch
	player_car car_ taxi drive_route tuning_workshop"
timeout 200 godot --headless --path . --script tools/dev/npc/gehweg_pruefung.gd >.tmp/npc/gehweg.log 2>&1 &
printf '%s\n' $TESTS | xargs -P 6 -I{} bash -c 'run {}'
wait
for f in .tmp/npc/*.log; do
	echo "== $f"
	grep -E "FAIL|Tests:|Parse Error|^        - |over asphalt|Knoten|Aufbau|GEHWEG" "$f" | head -12
done
if [ "${1:-}" = "fenster" ]; then
	timeout 420 godot --path . --resolution 1280x720 --script tools/dev/npc/npc_spiel.gd >.tmp/npc_spiel.txt 2>&1
	grep -E "^  (OK|FEHLT|Stich|auf|Erg)|NPC E|SCRIPT ERROR|Parse Error" .tmp/npc_spiel.txt | head -50
fi
