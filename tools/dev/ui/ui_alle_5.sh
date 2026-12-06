#!/usr/bin/env bash
# Runs every input test 5 times (window, no sound) and summarizes.
#   tools/dev/ui/ui_alle_5.sh [test ...]   Default: menue neu b2 b3 b4 b5 b6_ready b6_pad
set -uo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
OUT=".tmp/alle5"
mkdir -p "$OUT"
tests=("$@")
[ ${#tests[@]} -eq 0 ] && tests=(menue neu b2 b3 b4 b5 b6_ready b6_pad)
for t in "${tests[@]}"; do
  ok=0
  for i in $(seq 1 "${RUNS:-5}"); do
    log="$OUT/${t}_$i.log"
    case "$t" in
      menue|neu) script=tools/dev/ui/ui_e2e.gd; args=(-- "$t") ;;
      *) script="tools/dev/abnahme/${t}_input_test.gd"; [ -f "$script" ] || script="tools/dev/abnahme/${t}_test.gd"; args=() ;;
    esac
    perl -e 'alarm 1200; exec @ARGV' "$GODOT" --path . --audio-driver Dummy --script "$script" "${args[@]}" >"$log" 2>&1
    rc=$?
    if [ $rc -eq 0 ] && ! grep -qE "SCRIPT ERROR|FEHLER" "$log"; then ok=$((ok + 1)); fi
    echo "  $t Lauf $i: rc=$rc"
  done
  echo "TEST $t: $ok/${RUNS:-5} grün"
done
