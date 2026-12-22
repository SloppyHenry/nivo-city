#!/usr/bin/env bash
# Batched check run of the vehicle package (one schwer.sh call): native build with all Rust
# tests, import, then the affected Godot tests and the window runs, each group in parallel
# with its own user folder. SIMREF=1 re-records the traffic reference, SHOTS=0 skips windows.
set -u
T() { if command -v timeout >/dev/null; then timeout "$@"; else perl -e 'alarm shift; exec @ARGV' "$@"; fi; }
export -f T
WORK=$(mktemp -d)
export WORK
trap 'rm -rf "$WORK"' EXIT

tools/native_build.sh --check >"$WORK/nb.log" 2>&1
nb=$?
grep -E -A6 "^error|^warning|-->|panicked|test result" "$WORK/nb.log" | head -60
if [ $nb -ne 0 ]; then
	echo "NATIVE BUILD FAILED ($nb)"
	exit 1
fi
T 900 godot --headless --path . --import >/dev/null 2>&1

if [ "${SIMREF:-0}" = "1" ]; then
	T 900 godot --headless --path . -s res://tools/dev/messung/sim_reference.gd 2>&1 | grep SIMREF
fi

unit() {
	mkdir -p "$WORK/u_$1"
	XDG_DATA_HOME="$WORK/u_$1" T 600 godot --headless --path . -s res://tests/test_runner.gd \
		-- "nur=$1" >"$WORK/$1.log" 2>&1
	echo "== $1"
	grep -E "fehlgeschlagen|assert|SCRIPT ERROR|Parse Error" "$WORK/$1.log" | head -20
}
export -f unit
printf '%s\n' ${UNITS:-vehicle car taxi traffic player_mode_switch tuning_workshop drive_route \
	sim_reference} | xargs -P 4 -I{} bash -c 'unit {}'

window() {
	mkdir -p "$WORK/w_$1"
	local run=()
	if command -v xvfb-run >/dev/null && [ -z "${DISPLAY:-}" ]; then
		run=(xvfb-run -a -s "-screen 0 1600x900x24")
	fi
	XDG_DATA_HOME="$WORK/w_$1" T 600 ${run[@]+"${run[@]}"} godot --path . --resolution 1280x720 \
		--script "${@:2}" 2>&1 |
		grep -E "SHOT|RAEDER|   Auto|ERROR" | awk '!seen[$0]++' | tail -n 80
}
if [ "${SHOTS:-1}" = "1" ]; then
	rm -rf tools/dev/fahrzeuge/shots
	mkdir -p tools/dev/fahrzeuge/shots
	window still tools/dev/start.gd -- res://tools/dev/fahrzeuge/vehicle_shots.gd >"$WORK/a" &
	window traffic tools/dev/fahrzeuge/traffic_wheels.gd >"$WORK/b" &
	wait
	cat "$WORK/a" "$WORK/b"
fi
