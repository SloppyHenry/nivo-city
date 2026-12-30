#!/usr/bin/env bash
# Two games on one server ride the same subway train. Afterwards metro_two.py compares the notes:
# same train at the same second, the other passenger where they really stand.
#   tools/dev/ubahn/metro_two.sh [--headless]
#   HITCH=1000 tools/dev/ubahn/metro_two.sh   the first game stands still for 1 s on the way
set -uo pipefail
cd "$(dirname "$0")/../../.."
GODOT="${GODOT:-godot}"
PORT="${PORT:-24647}"
OUT=".tmp/ubahn_zwei"
WORLD="ubahn_zwei"
ACCOUNTS="ubahn_zwei_konten"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Nivo City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
rm -rf "$OUT" "$USERDATA/server/$WORLD" "$USERDATA/server/$ACCOUNTS.json"
mkdir -p "$OUT"
STARTED="$(date +%s)"
START=(--path . --script tools/dev/start.gd -- )
"$GODOT" --headless "${START[@]}" res://tools/dev/ubahn/metro_map_run.gd | grep UBAHN
"$GODOT" --headless --path . -- --server --port "$PORT" --karte ubahn_probe --welt "$WORLD" \
  --konten "$ACCOUNTS" >"$OUT/server.log" 2>&1 &
SERVER_PID=$!
trap 'kill "$SERVER_PID" 2>/dev/null; rm -rf "$USERDATA/server/$WORLD" "$USERDATA/server/$ACCOUNTS.json"' EXIT
for _ in $(seq 1 600); do
  grep -q "SERVER bereit" "$OUT/server.log" && break
  kill -0 "$SERVER_PID" 2>/dev/null || { cat "$OUT/server.log"; exit 1; }
  perl -e 'select(undef,undef,undef,0.2)'
done
guest() {
  perl -e 'alarm 420; exec @ARGV' "$GODOT" $MODE --resolution 1280x720 "${START[@]}" \
    res://tools/dev/ubahn/metro_guest.gd "$PORT" "$1" "$2" >"$OUT/$1.log" 2>&1
}
MODE="${1:-}"
guest Anna 0 &
A=$!
guest Ben 1 &
B=$!
STATE=0
wait $A || STATE=1
wait $B || STATE=1
grep -hE "UBAHN|SCRIPT ERROR|lehnt ab" "$OUT/Anna.log" "$OUT/Ben.log" | uniq -c | head -40
grep -E "SCRIPT ERROR|ERROR" "$OUT/server.log" | head
# A game that hung or failed leaves no notes worth comparing.
[ "$STATE" = 0 ] || { echo "UBAHN ZWEI FEHLER: ein Spiel lief nicht bis zum Ende"; exit 1; }
python3 tools/dev/ubahn/metro_two.py "$OUT" "$STARTED"
