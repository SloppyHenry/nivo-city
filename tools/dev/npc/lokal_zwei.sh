#!/usr/bin/env bash
# An evening in a pub in multiplayer: a dedicated server and two real games go in; both must
# show the same people doing the same, see each other sit, and get a seat only once.
#   [HEADLESS=1] tools/dev/npc/lokal_zwei.sh
# End: "LOKAL ERGEBNIS ok|FEHLER"; logs and pictures in .tmp/nacht_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
SERVER=lokal_server GAST=lokal_gast LONGEST="${LONGEST:-240}" tools/dev/npc/nacht_zwei.sh >.tmp/lokal_zwei.log 2>&1
grep -hE "LOKAL|SCRIPT ERROR" "$OUT/Anna.log" "$OUT/Ben.log"
python3 - "$OUT" <<'PY'
import json, sys

a, b = (json.load(open(f"{sys.argv[1]}/leute_{n}")) for n in ("Anna", "Ben"))
same = other = 0
for t, people in a:
    t2, there = min(b, key=lambda e: abs(e[0] - t))
    if abs(t2 - t) < 0.3:
        for k in people.keys() & there.keys():
            same, other = same + (people[k] == there[k]), other + (people[k] != there[k])
print(f"LOKAL gleiche Person und Bewegung {same} von {same + other}")
# A change of clip shows up to half a second apart.
log = open(f"{sys.argv[1]}/Anna.log").read() + open(f"{sys.argv[1]}/Ben.log").read()
ok = same > 100 and other < 0.08 * same and "LOKAL FEHLER" not in log and "LOKAL ok Ben: Verbindung" in log
print("LOKAL ERGEBNIS", "ok" if ok else "FEHLER")
PY
