#!/usr/bin/env python3
"""Compares the notes of both games of kino_zwei.sh: same film position, same guests."""
import json
import sys

# Largest accepted distance (s) between both games: the server's position, the own screen.
STATE, SCREEN = 0.15, 0.4

notes = [json.load(open(f"{sys.argv[1]}/{name}.json")) for name in ("Anna", "Ben")]
with_film = "film" in sys.argv[2:]
bad = 0


def apart(a, b, column, running):
    """Distances of the film positions of both games, each at the same moment."""
    out = []
    for row in a:
        near = min(b, key=lambda r: abs(r[0] - row[0]))
        if row[column] is None or near[column] is None or abs(near[0] - row[0]) > 0.5:
            continue
        since = near[0] - row[0] if running else 0.0
        out.append(abs(near[column] - since - row[column]))
    return sorted(out)


for hall in notes[0]:
    a, b = (n[hall] for n in notes)
    for part in ("laeuft", "pause"):
        for column, label, limit in ((1, "Server", STATE), (2, "Leinwand", SCREEN)):
            if column == 2 and not with_film:
                continue
            gaps = apart(a[part], b[part], column, part == "laeuft")
            ok = bool(gaps) and gaps[-1] <= limit
            bad += not ok
            text = f"Median {gaps[len(gaps) // 2]:.3f} s, höchstens {gaps[-1]:.3f} s" if gaps else "keine Werte"
            print(f"KINO {'ok' if ok else 'FEHLER'} Saal {hall} {part} {label}: {text} ({len(gaps)} Vergleiche)")
    one, two = set(a["gaeste"]), set(b["gaeste"])
    ok = len(one ^ two) <= 0.05 * max(len(one | two), 1)
    bad += not ok
    print(f"KINO {'ok' if ok else 'FEHLER'} Saal {hall} Gäste im Haus: {len(one)} und {len(two)}, verschieden {len(one ^ two)}")
sys.exit(1 if bad else 0)
