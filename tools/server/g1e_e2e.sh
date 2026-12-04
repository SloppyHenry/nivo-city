#!/usr/bin/env bash
# Ende-zu-Ende G1e: Verwaltungsdienst (Datei-Ablage) + headless Spielserver mit --dienst +
# headless Client. Prüft Einstellungen über die Datei, konten_url in der Auskunft,
# Registrierung beim Dienst, Beitritt mit Dienst-Sitzung, Chat (Spiel → Dienst), Online-Liste,
# Rauswurf aus der Verwaltung und Neustart-Kennzeichen. Keine echten Mails, nur Testwerte.
#   tools/server/g1e_e2e.sh
set -uo pipefail
cd "$(dirname "$0")/../.."
WURZEL="$PWD"
SERVER_REPO="${SERVER_REPO:-$WURZEL/../nivo-city-server}"
GODOT="${GODOT:-godot}"
SPIEL=24598 WEB=24591 KOPPLUNG=24592
OUT="$WURZEL/.gyro_tmp/g1e_e2e"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Neon Pixel City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Neon Pixel City"
EINST="$USERDATA/server/einstellungen.json"
rm -rf "$OUT" && mkdir -p "$OUT"
[ -f "$EINST" ] && cp "$EINST" "$OUT/einstellungen.sicher"
PIDS=()
FEHLER=0
aufraeumen() {
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done
  wait 2>/dev/null
  rm -f "$EINST" "$USERDATA/server/liste_token"
  [ -f "$OUT/einstellungen.sicher" ] && cp "$OUT/einstellungen.sicher" "$EINST"
  rm -rf "$USERDATA/server/g1e_e2e"
}
trap aufraeumen EXIT
pruefe() { if [ "$2" = 0 ]; then echo "E2E ok $1"; else echo "E2E FEHLER $1"; FEHLER=1; fi; }
warte_auf() { for _ in $(seq 1 150); do grep -q "$2" "$1" 2>/dev/null && return 0; perl -e 'select(undef,undef,undef,0.2)'; done; return 1; }

GEHEIM="e2e-geheimnis-nur-fuer-den-test-123456"
(cd "$SERVER_REPO" && cargo build -q -p npv-verwaltung) || exit 1
NPV_DB="datei:$OUT/verwaltung.json" NPV_DATEN="$USERDATA" NPV_WEB="127.0.0.1:$WEB" NPV_KOPPLUNG="127.0.0.1:$KOPPLUNG" \
  NPV_GEHEIMNIS="$GEHEIM" NPV_SCHLUESSEL="e2e-schluessel-nur-fuer-den-test-123456" NPV_TEST=1 NPV_LOG=text \
  NPV_WEB_DIR="$SERVER_REPO/verwaltung/web" NPV_ADMIN_NAME=Chef NPV_ADMIN_PASSWORT=e2e-admin-passwort \
  "$SERVER_REPO/target/debug/npv-verwaltung" >"$OUT/dienst.log" 2>&1 &
PIDS+=($!)
warte_auf "$OUT/dienst.log" "Verwaltung bereit" || { cat "$OUT/dienst.log"; exit 1; }

API="http://127.0.0.1:$WEB/api/admin"
DOSE="$OUT/cookies"
curl -fsS -c "$DOSE" -H 'content-type: application/json' -d '{"name":"Chef","passwort":"e2e-admin-passwort"}' "$API/anmelden" >/dev/null
CSRF="$(curl -fsS -b "$DOSE" "$API/ich" | python3 -c 'import json,sys;print(json.load(sys.stdin)["csrf"])')"
admin() { curl -sS -b "$DOSE" -H "x-csrf: $CSRF" -H 'content-type: application/json' -d "${2:-{\}}" "$API/$1"; }
admin einstellungen "{\"registrierung\":\"offen\",\"email_bestaetigung\":false,\"name\":\"E2E-Stadt\",\"konten_url\":\"http://127.0.0.1:$WEB/api/spiel\",\"max_spieler\":5}" >"$OUT/einst.json"
python3 -c "import json;d=json.load(open('$EINST'));assert d['name']=='E2E-Stadt' and d['max_spieler']==5" 2>/dev/null
pruefe "Einstellungen landen in der Datei des Spielservers" $?

NPC_DIENST_GEHEIMNIS="$GEHEIM" "$GODOT" --headless --path . -- --server --port "$SPIEL" --karte neontal \
  --welt g1e_e2e --dienst "ws://127.0.0.1:$KOPPLUNG" >"$OUT/server.log" 2>&1 &
PIDS+=($!)
warte_auf "$OUT/server.log" "SERVER bereit" || { cat "$OUT/server.log"; exit 1; }
warte_auf "$OUT/dienst.log" "Spielserver verbunden" || sleep 2
curl -fsS -b "$DOSE" "$API/uebersicht" | grep -q '"verbunden":true'
pruefe "Dienst sieht den gekoppelten Spielserver" $?

perl -e 'alarm 90; exec @ARGV' "$GODOT" --headless --path . --script tools/dev/abnahme/g1e_start.gd -- \
  --port "$SPIEL" --name Gina >"$OUT/client.log" 2>&1 &
CLIENT=$!
if warte_auf "$OUT/client.log" "E2E BEREIT_FUER_RAUSWURF"; then
  curl -fsS -b "$DOSE" "$API/uebersicht" | grep -q '"Gina"'
  pruefe "Online-Liste zeigt Gina" $?
  curl -fsS -b "$DOSE" "$API/chat" | grep -q "Hallo E2E"
  pruefe "Chat liegt in der Verwaltung" $?
  ID="$(curl -fsS -b "$DOSE" "$API/konten" | python3 -c 'import json,sys;print(json.load(sys.stdin)["konten"][0]["id"])')"
  admin "konten/$ID/rauswerfen" >/dev/null
fi
wait $CLIENT
pruefe "Client-Ablauf" $?
grep -h "^E2E" "$OUT/client.log"
curl -fsS -b "$DOSE" "$API/protokoll" | grep -q "beitritt"
pruefe "Protokoll enthält den Beitritt" $?
grep -q "e2e-passwort-123\|e2e-admin-passwort" "$OUT/dienst.log" "$OUT/server.log" "$OUT/verwaltung.json"
[ $? -ne 0 ]; pruefe "Keine Passwörter in Logs und Ablage" $?
echo "E2E ENDE Fehler: $FEHLER (Logs in $OUT)"
exit $FEHLER
