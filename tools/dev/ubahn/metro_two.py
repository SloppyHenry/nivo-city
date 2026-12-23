"""Compares what the two games of metro_two.sh noted at the same moments."""

import json
import math
import sys

# Both clocks may differ a little; at 14 m/s 0.3 s are about 4 m.
CLOCK_S = 0.3
# The other figure is shown a moment late, so it counts once both stand still (m).
PLACE_M = 0.15


def load(folder, name):
    with open(f"{folder}/{name}.json", encoding="utf-8") as f:
        return {n["t"]: n for n in json.load(f)}


def main(folder):
    anna, ben = load(folder, "Anna"), load(folder, "Ben")
    both = sorted(set(anna) & set(ben))
    ok = len(both) > 20
    gap = place = 0.0
    seen = 0
    for t in both:
        a, b = anna[t], ben[t]
        ok &= a["train"] == b["train"]
        gap = max(gap, math.dist(a["zug"], b["zug"]) / max(a["v"], b["v"], 4.0))
        if a["v"] < 2.0:
            continue
        for me, you in ((a, b), (b, a)):
            if "anderer" in me:
                seen += 1
                place = max(place, math.dist(me["anderer"][:3], you["ich"][:3]))
    ok &= gap < CLOCK_S and place < PLACE_M and seen > 20
    print(
        f"UBAHN ZWEI {'ok' if ok else 'FEHLER'}: {len(both)} Zeitpunkte, Zug höchstens "
        f"{gap:.2f} s versetzt, Mitspieler höchstens {place:.2f} m falsch ({seen} Mal gesehen)"
    )
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
