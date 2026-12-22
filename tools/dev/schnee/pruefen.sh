#!/usr/bin/env bash
# Batched check of snow and weather (one schwer.sh call): import, the affected unit tests in
# parallel, then the window run. TAG names the pictures, UNITS="" skips the tests, NUR limits
# the window run, SHOTS=0 skips it. BASE=<tar of the old files> runs WAS (default
# messen) on the old and the new state in turn, RUNDEN times.
set -u
# On disk, not in /tmp: that is memory on the build hosts, and the copy of the old state is big.
mkdir -p "$HOME/.cache/nivo-schnee"
WORK=$(mktemp -d "$HOME/.cache/nivo-schnee/XXXXXX")
export WORK
trap 'rm -rf "$WORK"' EXIT
trap 'exit 143' TERM INT HUP
timeout 900 godot --headless --path . --import >"$WORK/import.log" 2>&1
grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error" "$WORK/import.log" | head -20

unit() {
	mkdir -p "$WORK/u_$1"
	XDG_DATA_HOME="$WORK/u_$1" timeout 600 godot --headless --path . \
		-s res://tests/test_runner.gd -- "nur=$1" >"$WORK/$1.log" 2>&1
	echo "== $1"
	grep -E "bestanden|FAIL|assert|SCRIPT ERROR|Parse Error" "$WORK/$1.log" | head -20
}
export -f unit
printf '%s\n' ${UNITS-weather snow warm_grade district_ambience interior_city vehicle footsteps} |
	xargs -P 4 -I{} bash -c 'unit {}'

run=()
if command -v xvfb-run >/dev/null && [ -z "${DISPLAY:-}" ]; then
	run=(xvfb-run -a -s "-screen 0 1600x900x24")
fi
if [ "${SHOTS:-1}" = "1" ]; then
	uptime
	mkdir -p "$WORK/w"
	XDG_DATA_HOME="$WORK/w" timeout 560 ${run[@]+"${run[@]}"} godot --path . \
		--resolution 1600x900 --script tools/dev/schnee/schnee_bilder.gd \
		-- "tag=${TAG:-jetzt}" ${NUR:+"nur=$NUR"} 2>&1 |
		grep -E "SCHNEE|ERROR|   at:" | awk '!seen[$0]++' | head -120
fi

# One timing run: folder, tag.
measure() {
	mkdir -p "$WORK/m_$2"
	uptime
	(cd "$1" && XDG_DATA_HOME="$WORK/m_$2" timeout 250 ${run[@]+"${run[@]}"} godot --path . \
		--resolution 1600x900 --script tools/dev/schnee/schnee_bilder.gd \
		-- "tag=$2" "nur=${WAS:-messen}" 2>&1) | grep -E "Messung|Farbkurve|Dachh|Bild |SCRIPT ERROR|FEHLER" | sed "s/^/$2 /"
}
if [ -n "${BASE:-}" ]; then
	mkdir -p "$WORK/alt"
	rsync -a --exclude=/native/rust --exclude=/.tmp --exclude=/.git ./ "$WORK/alt/"
	tar -xf "$BASE" -C "$WORK/alt"
	mkdir -p "$WORK/alt/.tmp"
	(cd "$WORK/alt" && timeout 600 godot --headless --path . --import >/dev/null 2>&1)
	for k in ${RUNDEN:-1 2}; do
		measure "$WORK/alt" "alt$k"
		measure . "neu$k"
	done
fi
[ -z "${BASE:-}" ] || cp "$WORK"/alt/.tmp/schnee/alt* .tmp/schnee/ 2>/dev/null
