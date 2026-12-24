#!/usr/bin/env bash
# Night in front of a club in multiplayer: a dedicated server and two real games (windows)
# that stand at the same door; both have to show the same people doing the same.
#   [HEADLESS=1] tools/dev/npc/nacht_zwei.sh   (HEADLESS: compares without pictures)
# End: "NACHT ERGEBNIS ok|FEHLER"; pictures in .tmp/nacht_zwei/.
set -uo pipefail
cd "$(dirname "$0")/../../.."
# macOS has no timeout(1); with exec the server itself is what gets killed at the end.
command -v timeout >/dev/null || timeout() { exec perl -e 'alarm shift; exec @ARGV' "$@"; }
PORT="${PORT:-24671}"
OUT=".tmp/nacht_zwei"
USERDATA="$HOME/Library/Application Support/Godot/app_userdata/Nivo City"
[ "$(uname)" = "Darwin" ] || USERDATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
rm -rf "$OUT" "$USERDATA/server/nacht_zwei" "$USERDATA/server/nacht_zwei_konten.json"
mkdir -p "$OUT"
timeout "$((${LONGEST:-330} + 90))" godot --headless --path . --script "tools/dev/npc/${SERVER:-nacht_server}.gd" -- \
	--server --port "$PORT" --karte neontal --welt nacht_zwei --konten nacht_zwei_konten >"$OUT/server.log" 2>&1 &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null; rm -rf "$USERDATA/server/nacht_zwei" "$USERDATA/server/nacht_zwei_konten.json"' EXIT
for _ in $(seq 1 120); do
	[ -s "$OUT/ort.json" ] && break
	kill -0 $SERVER_PID 2>/dev/null || break
	sleep 1
done
grep -E "NACHT|SERVER bereit|ERROR" "$OUT/server.log" | head
for name in Anna Ben; do
	timeout "${LONGEST:-330}" godot ${HEADLESS:+--headless} --path . --audio-driver Dummy --resolution 1280x720 \
		--script "tools/dev/npc/${GAST:-nacht_gast}.gd" -- --port "$PORT" --name $name >"$OUT/$name.log" 2>&1 &
	eval "$name=$!"
done
wait "$Anna" "$Ben"
grep -hE "NACHT|SCRIPT ERROR" "$OUT/Anna.log" "$OUT/Ben.log" | sort | uniq -c
python3 - "$OUT" <<'PY'
import json, math, sys
a, b = (json.load(open(f"{sys.argv[1]}/{n}.json")) for n in ("Anna", "Ben"))
pairs = both = only = same = 0
far, counts, acts = [], [], {}
for t, people in a:
    t2, other = min(b, key=lambda e: abs(e[0] - t))
    if abs(t2 - t) > 0.15:
        continue
    pairs += 1
    counts.append(len(people))
    for i in set(people) | set(other):
        if i not in people or i not in other:
            only += 1
            continue
        both += 1
        p, q = people[i], other[i]
        far.append(math.hypot(p[0] - q[0], p[1] - q[1]))
        same += p[2:] == q[2:]
        acts[f"{p[2]}/{p[3]}"] = acts.get(f"{p[2]}/{p[3]}", 0) + 1
far.sort()
print(f"NACHT Vergleiche {pairs}, Leute am Lokal {min(counts, default=0)} bis {max(counts, default=0)}")
if both:
    print(f"NACHT gemeinsam {both}, nur bei einem {only}, gleiche Haltung {same / both:.3f}")
    print(f"NACHT Abstand m: Median {far[len(far) // 2]:.2f}, p95 {far[int(len(far) * 0.95)]:.2f}")
    print("NACHT Haltung/Reaktion:", acts)
ok = both > 0 and only <= 0.05 * both and same >= 0.95 * both and far[int(len(far) * 0.95)] < 0.6
print("NACHT ERGEBNIS", "ok" if ok else "FEHLER")
PY
