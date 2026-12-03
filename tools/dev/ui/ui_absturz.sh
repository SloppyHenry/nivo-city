#!/usr/bin/env bash
# Absturztest Spielstände: 10 Läufe, die Spielwelt wird beim Laden (Läufe 1-5) bzw. beim
# wiederholten Speichern (Läufe 6-10) hart beendet (KILL/TERM im Wechsel). Danach muss
# jeder Spielstand lesbar oder sauber als beschädigt erkannt sein.
set -uo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
DIR="$HOME/Library/Application Support/Godot/app_userdata/Neon Pixel City/spielstaende_absturz"
rm -rf "$DIR"
waits=(0.5 1.0 1.5 2.0 3.0 6.0 7.0 8.0 9.0 10.0)
fail=0
for i in $(seq 0 9); do
  mode=$([ "$i" -lt 5 ] && echo laden || echo speichern)
  "$GODOT" --path . --audio-driver Dummy --script tools/dev/ui/ui_absturz_lauf.gd -- "$mode" >"$LOG" 2>&1 &
  pid=$!
  sleep "${waits[$i]}"
  sig=$([ $((i % 2)) -eq 0 ] && echo TERM || echo KILL)
  kill -s "$sig" "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  bereit=$(grep -c "WELT BEREIT" "$LOG")
  echo "Lauf $((i + 1)) ($mode): nach ${waits[$i]} s $sig, Welt bereit: $bereit"
  "$GODOT" --headless --path . --script tools/dev/ui/ui_absturz_pruefen.gd >"$LOG" 2>&1 || fail=1
  grep -E "PLATZ .* (ok|beschädigt)|ABSTURZ PRÜFUNG" "$LOG" | tr '\n' ' '
  echo
  grep -q "ABSTURZ PRÜFUNG OK" "$LOG" || fail=1
done
rm -f "$LOG"
if [ "$fail" -eq 0 ]; then echo "ABSTURZTEST OK"; else echo "ABSTURZTEST FEHLER"; exit 1; fi
