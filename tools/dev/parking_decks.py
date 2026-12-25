#!/usr/bin/env python3
"""Floors and walls of the parking models for driving and walking, on the server as well.

Usage: python3 tools/dev/parking_decks.py <collision folder>
Reads `<model>_kollision.glb` from the Blender side (the game itself does not carry them) and
writes native/rust/src/decks/parking_decks.json, all lengths in cm in the model frame:
  boden   floor triangles: x, y, z of three corners each
  waende  upright faces: x, z, x, z, foot, top each
  dinge   furniture outdoors (hedges, lamps, machines …) from the models' lists: per piece
          x, y, z and degrees of each place
Models that are not in the folder (airport_decks.py) stay.
A model that is part of another one (PARTS) goes into that one: they stand at the same place.
"""
import json
import math
import struct
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "assets/models"
OUT = ROOT / "native/rust/src/decks/parking_decks.json"
PARTS = {"park_underground_interior": "park_underground_entry"}
# Faces flatter than this carry somebody, steeper than that stand in the way (normal, up part).
FLAT, STEEP = 0.7, 0.3
# Whoever stands this much (m) below an edge steps onto it instead of running into it.
STEP = 0.35
OUTDOORS = ("props", "strasse", "park", "pflanzen")
# Longest piece (m) of a wall whose foot or top runs uphill.
SLOPED = 0.5
TYPES = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}


def read(path: Path) -> list:
    """Triangles of all meshes as three corners each."""
    data = path.read_bytes()
    n = struct.unpack("<I", data[12:16])[0]
    gltf, body = json.loads(data[20 : 20 + n]), data[28 + n :]

    def values(index: int, width: int) -> list:
        a = gltf["accessors"][index]
        at = gltf["bufferViews"][a["bufferView"]].get("byteOffset", 0) + a.get("byteOffset", 0)
        kind = "<%d%s" % (a["count"] * width, TYPES[a["componentType"]])
        flat = struct.unpack_from(kind, body, at)
        return [flat[i : i + width] for i in range(0, len(flat), width)]

    out = []
    for node in gltf["nodes"]:
        move = node.get("translation", (0, 0, 0))
        for p in gltf["meshes"][node["mesh"]]["primitives"] if "mesh" in node else []:
            pts = [[a + b for a, b in zip(v, move)] for v in values(p["attributes"]["POSITION"], 3)]
            ids = [i for (i,) in values(p["indices"], 1)]
            out += [[pts[i] for i in ids[k : k + 3]] for k in range(0, len(ids), 3)]
    return out


def normal(t: list) -> tuple | None:
    a, b = ([t[k][i] - t[0][i] for i in range(3)] for k in (1, 2))
    n = (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
    length = math.hypot(*n)
    return tuple(v / length for v in n) if length > 1e-9 else None


def span(t: list, u: float) -> tuple | None:
    """Lowest and highest point of the (u, y) triangle at u."""
    ys = []
    for (u0, y0), (u1, y1) in zip(t, t[1:] + t[:1]):
        if min(u0, u1) <= u <= max(u0, u1) and abs(u1 - u0) > 1e-9:
            ys.append(y0 + (y1 - y0) * (u - u0) / (u1 - u0))
    return (min(ys), max(ys)) if len(ys) > 1 else None


def runs(tris: list, u: float) -> tuple:
    """Covered heights at u, touching ones joined."""
    out = []
    for lo, hi in sorted(s for s in (span(t, u) for t in tris) if s and s[1] - s[0] > 1e-4):
        if out and lo <= out[-1][1] + 0.02:
            out[-1][1] = max(out[-1][1], hi)
        else:
            out.append([lo, hi])
    return tuple((round(lo * 100), round(hi * 100)) for lo, hi in out)


def walls(tris: list) -> list:
    planes = defaultdict(list)
    for t in tris:
        n = normal(t)
        if n is None or abs(n[1]) >= STEEP:
            continue
        length = math.hypot(n[0], n[2])
        a = round(math.degrees(math.atan2(n[2], n[0])))
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        off = round(sum(p[0] * c + p[2] * s for p in t) / 3, 2) if length else 0
        planes[a, off].append([(p[2] * c - p[0] * s, p[1]) for p in t])
    out = []
    for (a, off), faces in planes.items():
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        cuts = sorted({round(u, 3) for t in faces for u, _ in t})
        sloped = any(abs(y0 - y1) > 0.02 and abs(u0 - u1) > SLOPED and not on_grid(t)
                     for t in faces for (u0, y0), (u1, y1) in zip(t, t[1:] + t[:1]))
        open_runs = {}
        for u0, u1 in zip(cuts, cuts[1:]):
            n = max(1, math.ceil((u1 - u0) / SLOPED)) if sloped else 1
            for k in range(n):
                lo, hi = u0 + (u1 - u0) * k / n, u0 + (u1 - u0) * (k + 1) / n
                now = runs(faces, (lo + hi) / 2)
                for r in [r for r in open_runs if r not in now]:
                    out.append((c, s, off, *open_runs.pop(r), *r))
                for r in now:
                    open_runs[r] = (open_runs.get(r, (lo,))[0], hi)
        out += [(c, s, off, *v, *r) for r, v in open_runs.items()]
    step = round(STEP * 100)
    lines = []
    for c, s, off, u0, u1, foot, top in out:
        if top - step > foot and u1 - u0 > 0.02:
            ends = [off * c - u0 * s, off * s + u0 * c, off * c - u1 * s, off * s + u1 * c]
            lines += [round(v * 100) for v in ends] + [foot, top - step]
    return lines


def on_grid(t: list) -> bool:
    """Whether the (u, y) triangle is half of an upright rectangle."""
    return len({round(u, 2) for u, _ in t}) == 2 and len({round(y, 2) for _, y in t}) == 2


def floors(tris: list) -> list:
    keep = [t for t in tris if (normal(t) or (0, 0, 0))[1] > FLAT]
    return [round(v * 100) for t in keep for p in t for v in p]


def things(path: Path) -> dict:
    """Places of the pieces that are models of their own outdoors, by "group/name"."""
    data = path.read_bytes()
    n = struct.unpack("<I", data[12:16])[0]
    extras = [node.get("extras", {}) for node in json.loads(data[20 : 20 + n])["nodes"]]
    raw = next((e["einrichtung_json"] for e in extras if "einrichtung_json" in e), "{}")
    listed = json.loads(raw) if isinstance(raw, str) else raw
    out = defaultdict(list)
    for part, _, x, y, z, turn, *_ in listed.get("orte", []):
        name = listed["teile"][part]
        group = next((g for g in OUTDOORS if (MODELS / g / f"{name}.glb").exists()), None)
        if group:
            out[f"{group}/{name}"] += [round(x * 100), round(z * 100), round(-y * 100), round(turn)]
    return dict(out)


def main() -> None:
    tris, pieces = defaultdict(list), defaultdict(dict)
    for path in sorted(Path(sys.argv[1]).glob("*_kollision.glb")):
        name = path.stem.removesuffix("_kollision")
        whole = PARTS.get(name, name)
        tris[whole] += read(path)
        for key, places in things(MODELS / "parken" / f"{name}.glb").items():
            pieces[whole].setdefault(key, []).extend(places)
    known = json.loads(OUT.read_text()) if OUT.exists() else {}
    out = known | {
        "parken/" + k: {"boden": floors(t), "waende": walls(t), "dinge": pieces[k]}
        for k, t in tris.items()
    }
    lines = [f" {json.dumps(k)}: {json.dumps(v, separators=(',', ':'))}" for k, v in out.items()]
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text("{\n" + ",\n".join(lines) + "\n}\n")
    for k, v in out.items():
        print(f"{k}: {len(v['boden']) // 9} floor triangles, {len(v['waende']) // 6} walls")


if __name__ == "__main__":
    main()
