#!/usr/bin/env bash
# Targeted checks for the player package: import, own and affected unit tests, window run.
cd "$(dirname "$0")/../../.."
perl -e "alarm 400; exec @ARGV" godot --headless --path . --import >/dev/null 2>&1
for t in avatar_jump use_key_after_car shop idle_gestures home_use_aim pad_binds player_mode_switch avatar_v2 home_use flat_home home_mood pad_controls; do
	echo "== $t"
	perl -e "alarm 300; exec @ARGV" godot --headless --path . -s res://tests/test_runner.gd -- nur=test_$t 2>&1 | grep -E "FAIL|Tests:|SCRIPT ERROR|Parse Error|^        - "
done
if [ "${1:-}" = "fenster" ]; then
	echo "== Fensterlauf"
	mkdir -p .tmp
	perl -e "alarm 500; exec @ARGV" godot --path . --resolution 1280x720 --script tools/dev/spieler/spieler_lauf.gd >.tmp/spieler_lauf.log 2>&1
	grep -E "^  |SPIELER|SCRIPT ERROR|Parse Error" .tmp/spieler_lauf.log
fi
