#!/usr/bin/env bash
# End to end: headless server, two clients in one home; both open and shut the
# fridge, switch the light and see what the other one does.
#   tools/dev/abnahme/hh_e2e.sh
set -uo pipefail
cd "$(dirname "$0")/../../.."
GODOT="${GODOT:-godot}"
PORT="${PORT:-24617}"
# Seconds to wait for "SERVER bereit" (a loaded machine needs more than 20 s).
START_WAIT="${START_WAIT:-120}"
WORLD="hh_e2e"
TLS="${1:-}"
OUT=".tmp/hh_e2e"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Nivo City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
SAVE="${SAVE:-$USERDATA/server/$WORLD/welt.json}"
ACCOUNTS="hh_e2e_konten"
rm -rf "$OUT" "$USERDATA/server/$WORLD" "$USERDATA/server/$ACCOUNTS.json"
mkdir -p "$OUT"
SERVER_PID=""
FAILED=0

stop_server() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null && wait "$SERVER_PID" 2>/dev/null
  SERVER_PID=""
}
trap 'stop_server; rm -rf "$USERDATA/server/$WORLD" "$USERDATA/server/$ACCOUNTS.json"' EXIT

start_server() {
  # SERVER_CMD: program that starts the server instead of the project (exported package,
  # container); it gets the same parameters. Then the world state lies under SAVE.
  local run=("$GODOT" --headless --path . --)
  [ -n "${SERVER_CMD:-}" ] && run=("$SERVER_CMD")
  "${run[@]}" --server --port "$PORT" --karte "${KARTE:-neontal}" --welt "$WORLD" --konten "$ACCOUNTS" $TLS \
    >"$OUT/server_$1.log" 2>&1 &
  SERVER_PID=$!
  for _ in $(seq 1 $((START_WAIT * 5))); do
    grep -q "SERVER bereit" "$OUT/server_$1.log" && return 0
    kill -0 "$SERVER_PID" 2>/dev/null || break
    perl -e 'select(undef,undef,undef,0.2)'
  done
  echo "FEHLER: Server startet nicht"
  cat "$OUT/server_$1.log"
  exit 1
}

client() {
  perl -e 'alarm 150; exec @ARGV' "$GODOT" --headless --path . \
    --script tools/dev/abnahme/hh_start.gd -- --port "$PORT" $TLS "$@"
}

start_server 1
client --role wirtin --name Anna --z 2 >"$OUT/anna.log" 2>&1 &
A=$!
client --role gast --name Ben --z 4 >"$OUT/ben.log" 2>&1 &
B=$!
wait $A || FAILED=1
wait $B || FAILED=1
grep -h "^E2E" "$OUT/anna.log" "$OUT/ben.log"
stop_server

if grep -h -E "SCRIPT ERROR|^ERROR" "$OUT"/*.log; then FAILED=1; fi
[ $FAILED -eq 0 ] && echo "E2E GESAMT ok" || echo "E2E GESAMT FEHLER"
exit $FAILED
