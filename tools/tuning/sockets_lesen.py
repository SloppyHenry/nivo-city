#!/usr/bin/env python3
"""Reads the tuning sockets of a full vehicle GLB (Vehicle_<id>.glb) as world transforms.

Usage: sockets_lesen.py <Vehicle_<id>.glb>  -> JSON on stdout:
{"SOCKET_Spoiler": {"position": [x,y,z], "rotation": [x,y,z,w], "skalierung": [x,y,z], "extras": {...}}, ...}
Space: glTF, Y up, front -Z (same as the game GLB). Also lists `_rad_`/Wheel nodes for checking.
"""
import json
import struct
import sys


def quat_mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz]


def rotate(q, v):
    x, y, z, w = q
    p = quat_mul(quat_mul(q, [v[0], v[1], v[2], 0.0]), [-x, -y, -z, w])
    return p[:3]


def main(path):
    data = open(path, "rb").read()
    length = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + length])
    nodes = gltf["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i

    def world(i):
        n = nodes[i]
        t, r, s = n.get("translation", [0, 0, 0]), n.get("rotation", [0, 0, 0, 1]), n.get("scale", [1, 1, 1])
        if i not in parent:
            return list(t), list(r), list(s)
        pt, pr, ps = world(parent[i])
        scaled = [t[k] * ps[k] for k in range(3)]
        moved = rotate(pr, scaled)
        return [pt[k] + moved[k] for k in range(3)], quat_mul(pr, r), [s[k] * ps[k] for k in range(3)]

    out = {}
    for i, n in enumerate(nodes):
        name = n.get("name", "")
        if name.startswith("SOCKET_") or name in ("Spoiler_Rear",):
            t, r, s = world(i)
            out[name] = {"position": [round(v, 5) for v in t], "rotation": [round(v, 6) for v in r],
                         "skalierung": [round(v, 5) for v in s], "extras": n.get("extras", {})}
    json.dump(out, sys.stdout, indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main(sys.argv[1])
