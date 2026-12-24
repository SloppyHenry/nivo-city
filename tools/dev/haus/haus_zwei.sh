#!/usr/bin/env bash
# A house that is only sold whole, with two real games on a dedicated server: Anna owns and
# furnishes it, Ben walks in, sees her and the furniture and cannot furnish.
#   tools/dev/haus/haus_zwei.sh   (needs a graphics card, see [InteriorCityScan])
# End: "HAUS ERGEBNIS ok|FEHLER"; logs and pictures in .tmp/nacht_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
SERVER=../haus/haus_zwei_server GAST=../haus/haus_zwei_gast LONGEST="${LONGEST:-420}" \
	tools/dev/npc/nacht_zwei.sh >.tmp/haus_zwei.log 2>&1
grep -hE "NACHT Server|SCRIPT ERROR" "$OUT/server.log"
grep -hE "LOKAL|SCRIPT ERROR|NACHT FEHLER" "$OUT/Anna.log" "$OUT/Ben.log"
ok=$(cat "$OUT/Anna.log" "$OUT/Ben.log" | grep -c "LOKAL ok .*: Verbindung")
if [ "$ok" = 2 ] && ! grep -q "LOKAL FEHLER" "$OUT/Anna.log" "$OUT/Ben.log"; then
	echo "HAUS ERGEBNIS ok"
else
	echo "HAUS ERGEBNIS FEHLER"
fi
