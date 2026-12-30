#!/usr/bin/env bash
# A house that is only sold whole and brings its own rooms, with two real games on a dedicated
# server: both walk through the street door; Anna owned and furnished it before it had these rooms.
#   [HAUS=group/model] tools/dev/haus/raeume_zwei.sh   (else the first such house; needs a graphics card, see [InteriorCityScan])
# End: "RAEUME ERGEBNIS ok|FEHLER"; logs and pictures in .tmp/nacht_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
SERVER=../haus/raeume_zwei_server GAST=../haus/raeume_zwei_gast LONGEST="${LONGEST:-420}" \
	tools/dev/npc/nacht_zwei.sh >.tmp/raeume_zwei.log 2>&1
grep -hE "NACHT Server|SCRIPT ERROR" "$OUT/server.log"
grep -hE "LOKAL|SCRIPT ERROR|NACHT FEHLER" "$OUT/Anna.log" "$OUT/Ben.log"
ok=$(cat "$OUT/Anna.log" "$OUT/Ben.log" | grep -c "LOKAL ok .*: Verbindung")
if [ "$ok" = 2 ] && ! grep -q "LOKAL FEHLER" "$OUT/Anna.log" "$OUT/Ben.log"; then
	echo "RAEUME ERGEBNIS ok"
else
	echo "RAEUME ERGEBNIS FEHLER"
fi
