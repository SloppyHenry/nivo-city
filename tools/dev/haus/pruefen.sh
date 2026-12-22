#!/usr/bin/env bash
# Targeted checks for Esc in the own home: import, unit tests, window run (arg: fenster).
cd "$(dirname "$0")/../../.."
lim() { perl -e 'alarm shift; exec @ARGV' "$@"; }
lim 400 godot --headless --path . --import >/dev/null 2>&1
for t in ${TESTS:-esc_in_home pets}; do
	echo "== $t"
	lim 300 godot --headless --path . -s res://tests/test_runner.gd -- nur=test_$t 2>&1 | grep -E "FAIL|Tests:|SCRIPT ERROR|Parse Error|^        - "
done
if [ "${1:-}" = "fenster" ]; then
	echo "== Fensterlauf"
	mkdir -p .tmp
	lim 500 godot --path . --resolution 1280x720 --script tools/dev/haus/haus_esc_lauf.gd >.tmp/haus_esc.log 2>&1
	grep -E "^  |ERGEBNIS|SCRIPT ERROR|Parse Error" .tmp/haus_esc.log
fi
