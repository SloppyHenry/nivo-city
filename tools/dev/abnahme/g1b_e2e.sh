#!/usr/bin/env bash
# End to end: headless server and two headless clients on localhost.
# Join, movement, rejected test booking, disconnect, world state, restart; measures latency and bandwidth.
#   [START_WAIT=120] tools/dev/abnahme/g1b_e2e.sh [--tls]
set -uo pipefail
cd "$(dirname "$0")/../../.."
GODOT="${GODOT:-godot}"
PORT="${PORT:-24599}"
# Seconds to wait for "SERVER bereit" (a loaded machine needs more than 20 s).
START_WAIT="${START_WAIT:-120}"
WORLD="g1b_e2e"
TLS="${1:-}"
OUT=".tmp/g1b_e2e"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Nivo City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
SAVE="${SAVE:-$USERDATA/server/$WORLD/welt.sqlite}"
ACCOUNTS="g1b_e2e_konten"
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
    --script tools/dev/abnahme/g1b_start.gd -- --port "$PORT" $TLS "$@"
}

start_server 1
client --role a --name Anna --z 2 >"$OUT/anna.log" 2>&1 &
A=$!
client --role b --name Ben --z 4 >"$OUT/ben.log" 2>&1 &
B=$!
wait $A || FAILED=1
wait $B || FAILED=1
grep -h "^E2E" "$OUT/anna.log" "$OUT/ben.log"
perl -e 'select(undef,undef,undef,1.0)'
stop_server

python3 - "$SAVE" "$USERDATA/server/$ACCOUNTS.json" <<'PY' || FAILED=1
import json, sqlite3, sys
db = sqlite3.connect(sys.argv[1])
world = {name: json.loads(text) for name, text in db.execute("SELECT name, json FROM teil")}
world["spieler"] = {id: json.loads(text) for id, text in db.execute("SELECT id, json FROM spieler")}
accounts = open(sys.argv[2]).read()
players = {p["profil"]["name"].lower(): p for p in world["spieler"].values()}
checks = {
    "Weltstand: Spieler unter Konto-ID": all(k.startswith("konto_") for k in world["spieler"]),
    "Konten: kein Passwort im Klartext": "e2e-passwort" not in accounts,
    "Konten: Anna und Ben": accounts.count('"nick"') == 2,
    "Weltstand: Anna 200 CR": players["anna"]["geld"]["bar"] == 200,
    "Weltstand: Ben 200 CR": players["ben"]["geld"]["bar"] == 200,
    "Weltstand: Lage zu Fuß": all(p["lage"]["modus"] == 1 for p in players.values()),
    "Weltstand: kein lokaler Spieler": "lokal" not in players,
    "Weltstand: Uhr läuft": world["uhr"]["sekunden"] > 10,
}
for name, ok in checks.items():
    print("E2E", "ok" if ok else "FEHLER", name)
sys.exit(0 if all(checks.values()) else 1)
PY

start_server 2
client --role pruefe --name Anna --geld 200 >"$OUT/pruefe.log" 2>&1 || FAILED=1
grep -h "^E2E" "$OUT/pruefe.log"
stop_server

# Guest without the map: the server runs its own map (Neontal under another name).
BASE="$(dirname "$(dirname "$(dirname "$SAVE")")")"
MAPDIR="$BASE/karten/e2e_serverkarte"
mkdir -p "$MAPDIR"
sed 's/Neontal/Serverstadt/g' resources/karten/neontal/karte.json >"$MAPDIR/karte.json"
KARTE=e2e_serverkarte
WORLD=g1b_e2e_karte
start_server 3
client --role ohnekarte --name Cleo >"$OUT/cleo.log" 2>&1 || FAILED=1
grep -h "^E2E" "$OUT/cleo.log"
stop_server
rm -rf "$MAPDIR" "$BASE/server/$WORLD"

if grep -h -E "SCRIPT ERROR|^ERROR" "$OUT"/*.log; then FAILED=1; fi
grep -h "^SERVER" "$OUT/server_1.log"
[ $FAILED -eq 0 ] && echo "E2E GESAMT ok" || echo "E2E GESAMT FEHLER"
exit $FAILED
