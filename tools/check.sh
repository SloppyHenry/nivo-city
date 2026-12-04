#!/usr/bin/env bash
# Qualitäts-Gate: MUSS nach jeder Änderung grün sein, bevor ein Schritt als fertig gilt.
#   0. Rust-Erweiterung bauen, falls cargo vorhanden (native/)
#   1. Projekt importieren und alle Skripte parsen (Fehler => Abbruch)
#   2. Unit-Tests ausführen
#   3. gdformat/gdlint aus .venv oder PATH, falls vorhanden
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
# Nur eine Instanz gleichzeitig (mehrere Sessions im selben Ordner).
LOCK=".godot/check.lock"
mkdir -p .godot
if ! mkdir "$LOCK" 2>/dev/null; then
  if kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null; then
    echo "FEHLER: check.sh läuft schon (PID $(cat "$LOCK/pid")). Bitte warten."
    exit 2
  fi
  rm -rf "$LOCK" && mkdir "$LOCK"  # verwaiste Sperre
fi
echo $$ >"$LOCK/pid"
trap 'rm -f "$LOG"; rm -rf "$LOCK"' EXIT
# Zeitlimit je Godot-Lauf (Sekunden), danach wird nur dieser Lauf beendet.
LIMIT="${CHECK_LIMIT:-600}"
limited() {
  perl -e 'alarm shift; exec @ARGV or die "exec: $!"' "$LIMIT" "$@"
  local rc=$?
  [ $rc -eq 142 ] && echo "FEHLER: Zeitlimit ${LIMIT} s überschritten: $*"
  return $rc
}

echo "==> 0/3 Rust-Erweiterung (native/)"
tools/native_build.sh --check || { echo "FEHLER: Rust-Erweiterung baut nicht."; exit 1; }

echo "==> 1/3 Import & Parse"
limited "$GODOT" --headless --path . --import >"$LOG" 2>&1
if grep -E "SCRIPT ERROR|Parse Error|Compile Error|ERROR:" "$LOG"; then
  echo "FEHLER: Godot meldet Skript-/Importfehler (siehe oben)."
  exit 1
fi
limited "$GODOT" --headless --path . -s res://tools/parse_all.gd >"$LOG" 2>&1
PARSE_EXIT=$?
if [ $PARSE_EXIT -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|Compile Error" "$LOG"; then
  grep -E "PARSE-FEHLER|SCRIPT ERROR|Parse Error|Compile Error|at: |Geprüft" "$LOG"
  echo "FEHLER: Mindestens ein Skript/eine Szene lässt sich nicht laden."
  exit 1
fi
grep "Geprüft" "$LOG"
echo "    ok"

echo "==> 2/3 Unit-Tests"
limited "$GODOT" --headless --path . -s res://tests/test_runner.gd >"$LOG" 2>&1
TEST_EXIT=$?
grep -E "  OK |  FAIL|        - |Tests:|SCRIPT ERROR|ERROR:" "$LOG"
if [ $TEST_EXIT -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$LOG"; then
  echo "FEHLER: Tests fehlgeschlagen."
  exit 1
fi

echo "==> 3/3 Format & Lint"
if test -x .venv/bin/gdformat && test -x .venv/bin/gdlint; then
  .venv/bin/gdformat --check src tests tools ||
    { echo "FEHLER: gdformat src tests tools ausführen."; exit 1; }
  .venv/bin/gdlint src tests tools ||
    { echo "FEHLER: gdlint src tests tools ausführen."; exit 1; }
elif command -v gdformat >/dev/null && command -v gdlint >/dev/null; then
  gdformat --check src tests tools || exit 1
  gdlint src tests tools || exit 1
else
  echo "    übersprungen (gdtoolkit nicht installiert)"
fi

echo "ALLES GRÜN"
