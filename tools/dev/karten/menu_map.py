#!/usr/bin/env python3
"""Cuts the small city behind the main menu (resources/menu/city/karte.json) out of the map of
Nivo: streets clipped to a rectangle, the buildings, plants and squares inside it, no terrain.
Usage: tools/dev/karten/menu_map.py [x0 z0 x1 z1]"""

import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
SOURCE = ROOT / "resources/karten/neontal/karte.json"
TARGET = ROOT / "resources/menu/city/karte.json"
BOX = [-90.0, -330.0, 360.0, 60.0]


def clip(a, b, box):
    """Part of the line a-b inside box as two shares 0..1, None outside."""
    lo, hi = 0.0, 1.0
    for axis, (low, high) in enumerate(((box[0], box[2]), (box[1], box[3]))):
        d = b[axis] - a[axis]
        if abs(d) < 1e-9:
            if not low <= a[axis] <= high:
                return None
            continue
        t0, t1 = sorted(((low - a[axis]) / d, (high - a[axis]) / d))
        lo, hi = max(lo, t0), min(hi, t1)
    return (lo, hi) if hi - lo > 1e-6 else None


def streets(m, box):
    at = {int(n["id"]): (n["x"], n["z"], n["y"]) for n in m["knoten"]}
    ids, nodes, out = {}, [], []

    def node(p):
        key = (round(p[0], 2), round(p[1], 2))
        if key not in ids:
            ids[key] = len(nodes)
            nodes.append({"id": ids[key], "x": key[0], "z": key[1], "y": 0.0})
        return ids[key]

    for s in m["segmente"]:
        line = [at[int(s["a"])], *s["points"], at[int(s["b"])]]
        run = []
        for a, b in zip(line, line[1:]):
            part = clip(a, b, box)
            if part is None:
                continue
            p, q = ([a[i] + (b[i] - a[i]) * t for i in (0, 1)] for t in part)
            if not run:
                run = [p]
            run.append(q)
        length = sum(abs(p[0] - q[0]) + abs(p[1] - q[1]) for p, q in zip(run, run[1:]))
        if length < 20.0 or s["kind"] != "strasse":
            continue
        new = {k: v for k, v in s.items() if k not in ("trasse", "profil")}
        new |= {"id": len(out), "a": node(run[0]), "b": node(run[-1])}
        new["points"] = [[p[0], p[1], 0.0] for p in run[1:-1]]
        out.append(new)
    return nodes, out


def main():
    box = [float(v) for v in sys.argv[1:5]] if len(sys.argv) > 4 else BOX
    m = json.loads(SOURCE.read_text())

    def inside(o):
        return box[0] < o["x"] < box[2] and box[1] < o["z"] < box[3]

    out = {k: m[k] for k in ("version", "kern_halb", "startwert", "max_steigung", "gebiete")}
    out["name"] = "Menu"
    out["groesse"] = {"breite": box[2] - box[0], "tiefe": box[3] - box[1]}
    out["grenzen"] = box
    out["spieler_start"] = {"x": (box[0] + box[2]) / 2, "z": (box[1] + box[3]) / 2, "rot": 0.0}
    out["knoten"], out["segmente"] = streets(m, box)
    out["kanal"] = []
    for key in ("tore", "wendehammer"):
        out[key] = []
    out["plaetze"] = [p for p in m["plaetze"] if inside(p)]
    houses = m["gebaeude"]
    out["gebaeude"] = {
        k: [h for h in v if inside(h)] if isinstance(v, list) else v for k, v in houses.items()
    }
    out["gruen"] = {"flaechen": [], "objekte": [o for o in m["gruen"]["objekte"] if inside(o)]}
    out["props"], out["viertel"] = [], []
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(len(out["segmente"]), "streets,", len(out["gebaeude"]["gesetzt"]), "houses")


main()
