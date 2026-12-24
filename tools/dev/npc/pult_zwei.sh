#!/usr/bin/env bash
# The desk of a club in multiplayer: a dedicated server and two real games; both must see the
# same show, with and without somebody at the desk, and only that player may change it.
#   [HEADLESS=1] tools/dev/npc/pult_zwei.sh
# End: "PULT ERGEBNIS ok|FEHLER"; logs and pictures in .tmp/nacht_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
SERVER=pult_server GAST=pult_gast LONGEST="${LONGEST:-300}" tools/dev/npc/nacht_zwei.sh >.tmp/pult_zwei.log 2>&1
grep -hE "LOKAL|SCRIPT ERROR" "$OUT/Anna.log" "$OUT/Ben.log"
python3 - "$OUT" <<'PY'
import json, sys

out = sys.argv[1]
ok = True
for part in ("auto", "pult"):
    a, b = (json.load(open(f"{out}/show_{part}_{n}")) for n in ("Anna", "Ben"))
    same = other = 0
    for t, *seen in a:
        t2, *there = min(b, key=lambda e: abs(e[0] - t))
        if abs(t2 - t) < 0.13:
            same, other = same + (seen == there), other + (seen != there)
    print(f"PULT {part}: gleiche Szene und gleicher Titel {same} von {same + other}")
    # A change of scene shows a moment apart.
    ok = ok and same >= 10 and other <= 0.15 * same
log = open(f"{out}/Anna.log").read() + open(f"{out}/Ben.log").read()
ok = ok and "LOKAL FEHLER" not in log and "LOKAL ok Ben: Verbindung" in log
print("PULT ERGEBNIS", "ok" if ok else "FEHLER")
PY
