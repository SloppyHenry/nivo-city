#!/usr/bin/env bash
# Two real games on a dedicated server grab the same car of the traffic at the same moment: one
# gets it, the other one is refused, nobody sees the original drive on, and it is back in the
# traffic once its driver has left.
#   [HEADLESS=1] tools/dev/fahrzeuge/nehmen.sh   End: "NEHMEN ERGEBNIS ok|FEHLER"
#   OHNE_NUMMER=1: only Anna gets in, on a server that leaves the car in its traffic: Ben then
#   sees it twice (the old mistake)
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
mkdir -p .tmp
export PORT="${PORT:-24697}"
SERVER=../fahrzeuge/nehmen_server GAST=../fahrzeuge/nehmen_gast LONGEST="${LONGEST:-420}" \
	tools/dev/npc/nacht_zwei.sh >.tmp/nehmen.log 2>&1
grep -hE "^NEHMEN|^NACHT|lehnt ab|SCRIPT ERROR" -A1 "$OUT"/*.log | grep -E "NEHMEN|NACHT|lehnt|ERROR|at:"
good="$(cat "$OUT"/*.log | grep -cE "^NEHMEN fertig")"
bad="$(cat "$OUT"/*.log | grep -cE "(NEHMEN|NACHT) FEHLER|SCRIPT ERROR")"
[ "$good" = 2 ] && [ "$bad" = 0 ] && echo "NEHMEN ERGEBNIS ok" || echo "NEHMEN ERGEBNIS FEHLER ($good von 2, $bad Fehler)"
