#!/usr/bin/env bash
# Street lamps in one schwer.sh call: import, outlines, preview pictures, the affected unit
# tests, then the window run (SHOTS=0 skips it, UNITS="" skips the tests).
set -u
W=$(mktemp -d "$HOME/.cache/nivo-laternen.XXXXXX")
trap 'rm -rf "$W"' EXIT
export XDG_DATA_HOME="$W/daten"
ls native/bin/*native* >/dev/null 2>&1 || tools/native_build.sh
timeout 1500 godot --headless --path . --import >"$W/import.log" 2>&1
grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error" "$W/import.log" | head -20
[ "${SOLID:-1}" = "1" ] && timeout 300 godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/solid_shapes.gd 2>&1 | grep -E "SOLID|ERROR"
for u in ${UNITS-graph street street_2 lamp_poles solid_shapes solid_city glb park_planner}; do
	echo "== $u"
	timeout 600 godot --headless --path . -s res://tests/test_runner.gd -- "nur=$u" 2>&1 |
		grep -E "bestanden|FAIL|assert|SCRIPT ERROR|Parse Error" | head -20
done
run=()
if command -v xvfb-run >/dev/null && [ -z "${DISPLAY:-}" ]; then
	run=(xvfb-run -a -s "-screen 0 1600x900x24")
fi
if [ "${SHOTS:-1}" = "1" ]; then
	[ "${THUMBS:-1}" = "1" ] && rm -f assets/textures/greenery_thumbs/strasse__{laterne_alt,doppellaterne}.png
	timeout 300 ${run[@]+"${run[@]}"} godot --path . -s res://tools/dev/bilder/greenery_thumbs.gd 2>&1 | grep -iE "thumb|bild|ERROR" | tail -3
	timeout 540 ${run[@]+"${run[@]}"} godot --path . --audio-driver Dummy --resolution 1280x720 \
		--script tools/dev/start.gd -- res://tools/dev/bilder/laternen_shot.gd 2>&1 |
		grep -E "LATERNEN|SCRIPT ERROR|SHADER ERROR|   at:" | awk '!s[$0]++' | head -40
fi
