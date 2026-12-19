#!/usr/bin/env bash
# Bridges and tunnels over the network (Paket 2, Punkt 3): the map of the p2 run
# (p2_bruecken_tunnel.gd must have run before) on a dedicated server; the server's own city
# is checked headless (p2_server.gd), a guest in a window loads the map from the server and
# checks bridge, tunnel and portals and drives through (p2_gast.gd).
#   tools/dev/abnahme/p2_net.sh
set -uo pipefail
cd "$(dirname "$0")/../../.."
GODOT="${GODOT:-godot}"
PORT="${PORT:-24631}"
OUT=".tmp/p2_net"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Nivo City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
SRC="$(dirname "$(ls "$USERDATA"/karten_p2_test/*/karte.json | head -1)")"
ID="p2_bruecken_tunnel"
DEST="$USERDATA/karten/$ID"
mkdir -p "$OUT"
rm -rf "$DEST" && cp -R "$SRC" "$DEST"
SERVER_PID=""
trap '[ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null; rm -rf "$DEST" "$USERDATA/server/p2_net" "$USERDATA/server/p2_net_konten.json"' EXIT
"$GODOT" --headless --path . --script tools/dev/abnahme/p2_server.gd -- "user://karten/$ID" >"$OUT/server_stadt.log" 2>&1
grep -E "^P2S" "$OUT/server_stadt.log"
"$GODOT" --headless --path . -- --server --port "$PORT" --karte "$ID" --welt p2_net --konten p2_net_konten \
  >"$OUT/server.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 1 600); do
  grep -q "SERVER bereit" "$OUT/server.log" && break
  kill -0 "$SERVER_PID" 2>/dev/null || { cat "$OUT/server.log"; exit 1; }
  perl -e 'select(undef,undef,undef,0.2)'
done
"$GODOT" --path . --script tools/dev/abnahme/p2_gast.gd -- --port "$PORT" >"$OUT/gast.log" 2>&1
grep -E "^P2 (ok|FEHLER|ERGEBNIS|MESSUNG)|^P2G" "$OUT/gast.log"
