#!/usr/bin/env bash
# Two real games (windows) on a dedicated server: Anna tunes her car, takes another one, drives
# and parks it; Ben joins after the first purchase and has to see every one of these cars as she
# built it. Pictures in .tmp/nacht_zwei/. End: "TUNING ERGEBNIS ok|FEHLER".
set -uo pipefail
cd "$(dirname "$0")/../.."
OUT=.tmp/nacht_zwei
export PORT="${PORT:-24693}"
SERVER=../../tuning/zwei_server GAST=../../tuning/zwei_gast LONGEST="${LONGEST:-480}" \
	tools/dev/npc/nacht_zwei.sh >.tmp/zwei_tuning.log 2>&1
grep -hE "^NACHT|SCRIPT ERROR" -A1 "$OUT"/*.log | grep -v "^--" | sort -u
good="$(grep -cE "^NACHT ok Ben" "$OUT/Ben.log")"
bad="$(cat "$OUT"/*.log | grep -cE "NACHT FEHLER|SCRIPT ERROR")"
[ "$good" = 6 ] && [ "$bad" = 0 ] && echo "TUNING ERGEBNIS ok" || echo "TUNING ERGEBNIS FEHLER ($good von 6, $bad Fehler)"
