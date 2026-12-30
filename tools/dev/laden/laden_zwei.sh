#!/usr/bin/env bash
# Shopping with two real games on a dedicated server: both empty the same shelf, one pays,
# the other one leaves without paying.
#   [HEADLESS=1] tools/dev/laden/laden_zwei.sh
# End: "LADEN ERGEBNIS ok|FEHLER"; logs and pictures in .tmp/nacht_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
SERVER=../laden/zwei_server GAST=../laden/zwei_gast LONGEST="${LONGEST:-240}" \
	tools/dev/npc/nacht_zwei.sh >.tmp/laden_zwei.log 2>&1
grep -hE "LOKAL|SCRIPT ERROR|NACHT FEHLER" "$OUT/Anna.log" "$OUT/Ben.log"
ok=$(cat "$OUT/Anna.log" "$OUT/Ben.log" | grep -c "LOKAL ok .*: Verbindung")
if [ "$ok" = 2 ] && ! grep -q "LOKAL FEHLER" "$OUT/Anna.log" "$OUT/Ben.log"; then
	echo "LADEN ERGEBNIS ok"
else
	echo "LADEN ERGEBNIS FEHLER"
fi
