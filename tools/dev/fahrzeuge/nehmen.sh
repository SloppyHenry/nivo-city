#!/usr/bin/env bash
# Two real games on a dedicated server grab the same car of the traffic at the same moment: one
# gets it, the other one is refused, nobody sees the original drive on, and it is back in the
# traffic once its driver has left. Before that both compare all street heights with the server.
#   [HEADLESS=1] [MAL=3] tools/dev/fahrzeuge/nehmen.sh   End: "NEHMEN ERGEBNIS ok|FEHLER"
#   Runs MAL times (1) at a fixed place on a hill and at one in the flat city; ORT=x,z: only there
#   OHNE_NUMMER=1: only Anna gets in, on a server that leaves the car in its traffic: Ben then
#   sees it twice (the old mistake)
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
HILL="1595,516"
CITY="8,190"
mkdir -p .tmp
export PORT="${PORT:-24697}"

# One run at place $1 (x,z); its log and pictures stay in .tmp/nehmen_$2.
run() {
	ORT="$1" SERVER=../fahrzeuge/nehmen_server GAST=../fahrzeuge/nehmen_gast LONGEST="${LONGEST:-420}" \
		tools/dev/npc/nacht_zwei.sh >.tmp/nehmen.log 2>&1
	grep -hE "^NEHMEN|^NACHT|lehnt ab|SCRIPT ERROR" -A1 "$OUT"/*.log | grep -E "NEHMEN|NACHT|lehnt|ERROR|at:"
	good="$(cat "$OUT"/*.log | grep -cE "^NEHMEN fertig")"
	bad="$(cat "$OUT"/*.log | grep -cE "(NEHMEN|NACHT) FEHLER|SCRIPT ERROR")"
	rm -rf ".tmp/nehmen_$2" && cp -r "$OUT" ".tmp/nehmen_$2"
	[ "$good" = 2 ] && [ "$bad" = 0 ] && echo "NEHMEN $2 ($1): ok" && return
	echo "NEHMEN $2 ($1): FEHLER ($good von 2, $bad Fehler)"
	return 1
}

failed=0
for k in $(seq 1 "${MAL:-1}"); do
	if [ -n "${ORT:-}" ]; then
		run "$ORT" "ort_$k" || failed=$((failed + 1))
		continue
	fi
	run "$HILL" "huegel_$k" || failed=$((failed + 1))
	run "$CITY" "stadt_$k" || failed=$((failed + 1))
done
[ "$failed" = 0 ] && echo "NEHMEN ERGEBNIS ok" || { echo "NEHMEN ERGEBNIS FEHLER ($failed)"; exit 1; }
