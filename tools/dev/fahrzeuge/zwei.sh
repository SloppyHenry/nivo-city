#!/usr/bin/env bash
# Two real games (windows) on a dedicated server in front of the fire station: both have to
# show the same cars (type, colour, place) and the same gates while the fire engine leaves;
# then one drives off and the other one looks at the car. Pictures in .tmp/nacht_zwei/.
# End: "FLOTTE ERGEBNIS ok|FEHLER".
set -uo pipefail
cd "$(dirname "$0")/../../.."
OUT=.tmp/nacht_zwei
export PORT="${PORT:-24691}"
# On macOS the server outlives the shell function that started it.
trap 'pkill -f "zwei_server.gd -- --server --port $PORT "' EXIT
SERVER=../fahrzeuge/zwei_server GAST=../fahrzeuge/zwei_gast LONGEST="${LONGEST:-420}" \
	tools/dev/npc/nacht_zwei.sh >.tmp/zwei.log 2>&1
grep -hE "^NACHT (Anna|Ben|Server|FEHLER)|SCRIPT ERROR" "$OUT"/*.log | sort -u
python3 - "$OUT" <<'PY'
import json, math, sys

a, b = (json.load(open(f"{sys.argv[1]}/{n}.json")) for n in ("Anna", "Ben"))
both = only = look = 0
far, gates, types, top = [], [], set(), 0.0
for t, cars, open_a in a:
    t2, other, open_b = min(b, key=lambda e: abs(e[0] - t))
    if abs(t2 - t) > 0.15:
        continue
    only += len(cars.keys() ^ other.keys())
    for k in cars.keys() & other.keys():
        p, q = cars[k], other[k]
        both += 1
        look += p[2:] == q[2:]
        types.add(p[2])
        far.append(math.hypot(p[0] - q[0], p[1] - q[1]))
    gates += [abs(x - y) for x, y in zip(open_a, open_b)]
    top = max([top, *open_a])
far.sort()
print(f"FLOTTE gemeinsam {both}, nur bei einem {only}, gleiches Aussehen {look}, Typen {sorted(types)}")
if far:
    print(f"FLOTTE Abstand m: Median {far[len(far) // 2]:.2f}, p95 {far[int(len(far) * 0.95)]:.2f}")
print(f"FLOTTE Tore: am weitesten offen {top:.2f}, größter Unterschied {max(gates, default=-1):.2f}")
ok = both > 0 and look == both and only <= 0.05 * both and top > 0.9 and max(gates) < 0.6
print("FLOTTE ERGEBNIS", "ok" if ok else "FEHLER")
PY
