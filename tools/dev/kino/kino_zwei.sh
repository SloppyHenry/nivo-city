#!/usr/bin/env bash
# Two real games (with small windows) on a dedicated server, together in halls 2 to 5 of the large
# cinema. With the browser program (NIVO_CINEMA_BROWSER, macOS) the film really plays in both.
#   tools/dev/kino/kino_zwei.sh
# Needs a graphics card: without one a MultiMesh tells no places, so no house is found.
# End: "KINO GESAMT ok|FEHLER"; logs and notes in .tmp/kino_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
command -v timeout >/dev/null || timeout() { exec perl -e 'alarm shift; exec @ARGV' "$@"; }
PORT="${PORT:-24717}"
OUT=".tmp/kino_zwei"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Nivo City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
clean() { rm -rf "$USERDATA/server/kino_zwei" "$USERDATA/server/kino_zwei_konten.json"; }
clean
rm -rf "$OUT"
mkdir -p "$OUT"
timeout 1500 godot --headless --path . --script tools/dev/kino/kino_zwei_server.gd -- \
	--server --port "$PORT" --karte kino_probe --welt kino_zwei --konten kino_zwei_konten >"$OUT/server.log" 2>&1 &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null; clean' EXIT
for _ in $(seq 1 240); do
	[ -s "$OUT/bereit" ] && break
	kill -0 $SERVER_PID 2>/dev/null || break
	sleep 1
done
grep -E "KINO|SERVER|ERROR" "$OUT/server.log" | head
for name in Anna Ben; do
	timeout 1200 godot --path . --resolution 640x360 --audio-driver Dummy --script tools/dev/start.gd -- \
		res://tools/dev/kino/kino_zwei_gast.gd --port "$PORT" --name $name >"$OUT/$name.log" 2>&1 &
	eval "$name=$!"
done
wait "$Anna" "$Ben"
for name in Anna Ben; do
	echo "== $name"
	grep -E "KINO|OK  |FEHLT|SCRIPT ERROR" -A1 "$OUT/$name.log" | grep -vE "^--|Treffpunkt.*[a-z]_[0-9]$|^ *at:"
done
bad=0
python3 tools/dev/kino/kino_zwei.py "$OUT" ${NIVO_CINEMA_BROWSER:+film} || bad=1
[ "$(cat "$OUT"/*.log | grep -c "KINO ERGEBNIS ok")" = 2 ] || bad=1
grep -h "SCRIPT ERROR" "$OUT"/*.log && bad=1
[ $bad = 0 ] && echo "KINO GESAMT ok" || echo "KINO GESAMT FEHLER"
exit $bad
