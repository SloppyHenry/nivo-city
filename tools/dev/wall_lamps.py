#!/usr/bin/env python3
"""Finds wall lamps of the houses that hang too low above the floor, landing or step below them.

    python3 tools/dev/wall_lamps.py [--fix]

The lamps come from the list `einrichtung_json` of each model, the floors from its geometry.
`--fix` lifts them to `WANTED` above what one stands on (below the ceiling) in that list; the
geometry is never changed.
"""

import json
import math
import struct
import sys
from pathlib import Path

MODELS = Path(__file__).resolve().parents[2] / "assets/models"
LOW = 1.2  # a wall lamp below this is one to bump into; reading lamps hang above it (m)
WANTED = 2.0
HEAD = 0.3  # room left below a ceiling (m)
CELL = 1.0
OUT = (0.25, 0.6)  # where one stands in front of the lamp (m from the wall)
OTHER_STAGES = ("_fern", "_mitte", "_schnee", "_winter")  # not what one walks on
SIZES = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}


def load(path: Path):
    data = path.read_bytes()
    length = struct.unpack("<I", data[12:16])[0]
    return data, json.loads(data[20 : 20 + length]), data[28 + length :]


def values(gltf: dict, blob: bytes, index: int, width: int) -> list:
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    code = SIZES[acc["componentType"]]
    size = struct.calcsize(code) * width
    step = view.get("byteStride", size)
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    form = "<%d%s" % (width, code)
    return [struct.unpack_from(form, blob, start + i * step) for i in range(acc["count"])]


def matrix(node: dict) -> list:
    if "matrix" in node:
        m = node["matrix"]
        return [[m[r], m[r + 4], m[r + 8], m[r + 12]] for r in range(3)]
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    s = node.get("scale", (1, 1, 1))
    t = node.get("translation", (0, 0, 0))
    rot = [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]
    return [[rot[r][c] * s[c] for c in range(3)] + [t[r]] for r in range(3)]


def times(a: list, b: list) -> list:
    out = [[sum(a[r][k] * b[k][c] for k in range(3)) for c in range(4)] for r in range(3)]
    for r in range(3):
        out[r][3] += a[r][3]
    return out


def triangles(gltf: dict, blob: bytes) -> list:
    """All triangles of the model in the axes of the game (y up)."""
    out = []
    todo = [(i, matrix({})) for i in gltf["scenes"][gltf.get("scene", 0)]["nodes"]]
    while todo:
        index, parent = todo.pop()
        node = gltf["nodes"][index]
        xf = times(parent, matrix(node))
        todo += [(c, xf) for c in node.get("children", [])]
        if "mesh" not in node or any(k in node.get("name", "") for k in OTHER_STAGES):
            continue
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            if prim.get("mode", 4) != 4:
                continue
            raw = values(gltf, blob, prim["attributes"]["POSITION"], 3)
            pts = [
                tuple(sum(xf[r][k] * p[k] for k in range(3)) + xf[r][3] for r in range(3))
                for p in raw
            ]
            if "indices" in prim:
                ids = [v[0] for v in values(gltf, blob, prim["indices"], 1)]
            else:
                ids = list(range(len(pts)))
            out += [(pts[ids[i]], pts[ids[i + 1]], pts[ids[i + 2]]) for i in range(0, len(ids), 3)]
    return out


def grid(tris: list) -> dict:
    """The faces one can be above or below (not the walls), sorted into squares of CELL m."""
    out = {}
    for a, b, c in tris:
        det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if abs(det) < 1e-6:
            continue
        xs = (a[0], b[0], c[0])
        zs = (a[2], b[2], c[2])
        for i in range(int(min(xs) // CELL), int(max(xs) // CELL) + 1):
            for k in range(int(min(zs) // CELL), int(max(zs) // CELL) + 1):
                out.setdefault((i, k), []).append((a, b, c, det))
    return out


def level(faces: dict, x: float, z: float) -> list:
    """(height, faces up) of every face straight above or below the point."""
    hits = []
    for a, b, c, det in faces.get((int(x // CELL), int(z // CELL)), []):
        u = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / det
        v = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / det
        if u >= -1e-6 and v >= -1e-6 and u + v <= 1 + 1e-6:
            hits.append((u * a[1] + v * b[1] + (1 - u - v) * c[1], det < 0))
    return hits


def stand(faces: dict, x: float, y: float, z: float, turn: float) -> tuple:
    """What one stands on below the lamp and the ceiling above that; None without a floor."""
    ahead = (-math.sin(math.radians(turn)), -math.cos(math.radians(turn)))
    floor, roof = None, float("inf")
    for out in OUT:
        hits = level(faces, x + ahead[0] * out, z + ahead[1] * out)
        below = [h for h, up in hits if up and h < y + 0.1]
        if not below:
            continue
        top = max(below)
        if floor is None or top > floor:
            floor = top
    if floor is None:
        return None, roof
    for out in OUT:
        hits = level(faces, x + ahead[0] * out, z + ahead[1] * out)
        roof = min([roof] + [h for h, up in hits if not up and h > floor + 1.2])
    return floor, roof


def check(path: Path, fix: bool) -> tuple:
    data, gltf, blob = load(path)
    holder = next(
        (n for n in gltf.get("nodes", []) if "einrichtung_json" in n.get("extras", {})), None
    )
    if holder is None:
        return 0, []
    pieces = json.loads(holder["extras"]["einrichtung_json"])
    if not isinstance(pieces, dict):
        return 0, []
    lamps = [o for o in pieces["orte"] if pieces["teile"][o[0]].startswith("wandleuchte")]
    if not lamps:
        return 0, []
    faces = grid(triangles(gltf, blob))
    low = []
    for o in lamps:
        x, y, z = o[2], o[4], -o[3]
        floor, roof = stand(faces, x, y, z, o[5])
        if floor is None or y - floor >= LOW:
            continue
        new = round(min(floor + WANTED, roof - HEAD), 3)
        low.append((pieces["teile"][o[0]], o[2], o[3], o[4], round(y - floor, 2), new))
        if fix and new > y:
            o[4] = new
    if fix and low:
        holder["extras"]["einrichtung_json"] = json.dumps(pieces, ensure_ascii=False)
        text = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        rest = data[20 + struct.unpack("<I", data[12:16])[0] :]
        head = struct.pack("<4sII", b"glTF", 2, 20 + len(text) + len(rest))
        path.write_bytes(head + struct.pack("<I4s", len(text), b"JSON") + text + rest)
    return len(lamps), low


def main() -> int:
    fix = "--fix" in sys.argv
    total, found = 0, 0
    for path in sorted(MODELS.rglob("*.glb")):
        count, low = check(path, fix)
        total += count
        found += len(low)
        for name, x, y, z, gap, new in low:
            where = path.relative_to(MODELS)
            print(f"{where}: {name} at {x},{y},{z} hangs {gap} m high -> {new}")
    print(f"{total} wall lamps, {found} too low")
    return 1 if found and not fix else 0


if __name__ == "__main__":
    sys.exit(main())
