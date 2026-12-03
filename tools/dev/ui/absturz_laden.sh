#!/usr/bin/env bash
# Absturztest: Spiel 10x während des Ladens beenden (SIGTERM/SIGKILL im Wechsel),
# Läufe 1-3 kalt (Neontals Cache gelöscht, Abbruch mitten im Planen/Schreiben).
# Danach muss ein normaler Lauf ohne Fehler das erste Bild erreichen.
set -uo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
CACHE="$HOME/Library/Application Support/Godot/app_userdata/Neon Pixel City/cache"
LOG="$(mktemp)"
waits=(2 9 20 0.4 0.8 1.2 1.6 2.0 0.6 1.0)
for i in $(seq 0 9); do
  # nur Neontals Standardkarte (Bonn teilt sich user://; d41d8cd9 = leerer Kartenordner)
  [ "$i" -eq 0 ] && rm -f "$CACHE"/city_neontal_d41d8cd9.cache "$CACHE"/streets_neontal_d41d8cd9.cache
  "$GODOT" --path . --script tools/dev/messung/ladezeit_fenster.gd >"$LOG" 2>&1 &
  pid=$!
  sleep "${waits[$i]}"
  sig=$([ $((i % 2)) -eq 0 ] && echo TERM || echo KILL)
  kill -s "$sig" "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  echo "Lauf $((i + 1)): nach ${waits[$i]} s $sig"
done
ls "$CACHE" "$CACHE/meshes" 2>/dev/null | grep -c "tmp" | xargs echo "tmp-Reste:"
"$GODOT" --path . --script tools/dev/messung/ladezeit_fenster.gd >"$LOG" 2>&1 &
pid=$!
for _ in $(seq 1 90); do
  sleep 2
  kill -0 "$pid" 2>/dev/null || break
done
kill "$pid" 2>/dev/null
grep -E "Welt|nach" "$LOG"
if grep -q "erstes Bild" "$LOG" && ! grep -E "SCRIPT ERROR|^ERROR" "$LOG" | grep -v "leaked\|in use at exit\|PagedAllocator" | grep -q .; then
  echo "ABSTURZTEST OK"
else
  grep -E "ERROR" "$LOG" | head -20
  echo "ABSTURZTEST FEHLER"
  exit 1
fi
