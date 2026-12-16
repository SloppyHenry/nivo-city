#!/usr/bin/env python3
"""Finds the baked-in licence plates of a game car GLB (glTF space: Y up, front at -Z).

Usage: kennzeichen_lesen.py <car.glb>
Prints {"vorn": {"mitte": [x, y, z], "groesse": [w, h]}, "hinten": {...}}: for each end the
flattest small rectangle of one colour centred at x = 0 that faces outward. The game covers
it with the player's own plate text.
"""
import json
import struct
import sys

WIDTH = (0.3, 0.7)
HEIGHT = (0.06, 0.2)
DEPTH = 0.05


def read(path):
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + size])
    return gltf, data[20 + size + 8:]


def positions(gltf, blob, index):
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", 12)
    return [struct.unpack_from("<3f", blob, start + k * stride) for k in range(acc["count"])]


def candidates(gltf, blob):
    """Per material and end: the box of its vertices in the outer 30 cm, near x = 0."""
    ends = {}
    for node in gltf["nodes"]:
        if "mesh" not in node or node.get("name", "").endswith("_fern"):
            continue
        for prim in gltf["meshes"][node["mesh"]]["primitives"]:
            pts = positions(gltf, blob, prim["attributes"]["POSITION"])
            ends.setdefault("all", []).extend(pts)
            ends.setdefault(prim.get("material", -1), []).extend(pts)
    z_lo = min(p[2] for p in ends["all"])
    z_hi = max(p[2] for p in ends["all"])
    del ends["all"]
    found = {}
    for pts in ends.values():
        for name, edge, sign in (("vorn", z_lo, -1.0), ("hinten", z_hi, 1.0)):
            near = [p for p in pts if (p[2] - edge) * sign > -0.7 and abs(p[0]) < 0.45]
            if not near:
                continue
            lo = [min(p[i] for p in near) for i in range(3)]
            hi = [max(p[i] for p in near) for i in range(3)]
            w, h, d = hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]
            centred = abs(hi[0] + lo[0]) < 0.06
            if WIDTH[0] <= w <= WIDTH[1] and HEIGHT[0] <= h <= HEIGHT[1] and d <= DEPTH and centred:
                outer = hi[2] if sign > 0 else lo[2]
                score = abs(outer - edge)
                if name not in found or score < found[name][0]:
                    mid = [0.0, round((lo[1] + hi[1]) / 2, 3), round(outer, 3)]
                    found[name] = (score, {"mitte": mid, "groesse": [round(w, 3), round(h, 3)]})
    return {k: v[1] for k, v in found.items()}


if __name__ == "__main__":
    print(json.dumps(candidates(*read(sys.argv[1]))))
