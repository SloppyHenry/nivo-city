#!/usr/bin/env python3
"""Fits an exported model of the big wheel to what the game expects of a house.

- The cornice of the platform, 10 cm above the last step of the stairs, goes down to the floor.
- The screens of the desk face the operator.
- Doors of rooms are called `mondrad_tuer_…` and know how far they open (`oeffnen_grad`); a turn
  of their node goes into the mesh, as the game reads only where a leaf hangs.
- The ground plan ends with the bridge at the edge of the canal: beyond it is the sidewalk.

Usage: fit_model.py <model.glb> …   (in place; a model that fits already stays as it is)
"""

import json
import struct
import sys

FLOOR = 5.0
TOP = 5.11
SIDE = 21.0  # the cornice ends out there, the stringers of the stairs do not
STRIPS = ((16.99, 17.16), (-13.16, -12.99))
SCREENS = "pult_schirme"
FLIPPED = "zum_bediener"
DOOR = "tuer_"
PLAN = "grundriss_json"
BRIDGE = (-42.5, -38.0)  # end of the bridge as modelled, end over the water
PREFIX = "mondrad_"


class Model:
    def __init__(self, path: str) -> None:
        with open(path, "rb") as f:
            data = f.read()
        size = struct.unpack_from("<I", data, 12)[0]
        self.doc = json.loads(data[20 : 20 + size])
        self.blob = bytearray(data[28 + size :])

    def save(self, path: str) -> None:
        while len(self.blob) % 4:
            self.blob.append(0)
        self.doc["buffers"][0]["byteLength"] = len(self.blob)
        text = json.dumps(self.doc, ensure_ascii=False, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        head = struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(self.blob))
        with open(path, "wb") as f:
            f.write(head + struct.pack("<II", len(text), 0x4E4F534A) + text)
            f.write(struct.pack("<II", len(self.blob), 0x004E4942) + self.blob)

    def node(self, name: str) -> dict:
        return next(n for n in self.doc["nodes"] if n.get("name") == name)

    def primitives(self, node: dict) -> list:
        return self.doc["meshes"][node["mesh"]]["primitives"]

    def places(self, index: int, width: int) -> list:
        acc = self.doc["accessors"][index]
        view = self.doc["bufferViews"][acc["bufferView"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        step = view.get("byteStride", width)
        return [start + i * step for i in range(acc["count"])]

    def turned(self, index: int) -> int:
        """A copy of the vectors of accessor [index], a quarter turn around the height."""
        rows = [struct.unpack_from("<3f", self.blob, at) for at in self.places(index, 12)]
        rows = [(z, y, -x) for x, y, z in rows]
        while len(self.blob) % 4:
            self.blob.append(0)
        view = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": 12 * len(rows)}
        self.blob += b"".join(struct.pack("<3f", *r) for r in rows)
        self.doc["bufferViews"].append(view)
        acc = dict(self.doc["accessors"][index], bufferView=len(self.doc["bufferViews"]) - 1)
        acc.pop("byteOffset", None)
        if "min" in acc:
            acc["min"] = [min(c) for c in zip(*rows)]
            acc["max"] = [max(c) for c in zip(*rows)]
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"]) - 1


def level_cornice(m: Model) -> int:
    moved = 0
    for prim in m.primitives(m.node("fest")):
        for at in m.places(prim["attributes"]["POSITION"], 12):
            x, y, z = struct.unpack_from("<3f", m.blob, at)
            if FLOOR + 0.001 < y < TOP and abs(x) > SIDE and any(a < z < b for a, b in STRIPS):
                struct.pack_into("<f", m.blob, at + 4, FLOOR)
                moved += 1
    return moved


def turn_screens(m: Model) -> int:
    node = m.node(SCREENS)
    if node.setdefault("extras", {}).get(FLIPPED):
        return 0
    node["extras"][FLIPPED] = True
    prims = m.primitives(node)
    for index in {p["attributes"]["NORMAL"] for p in prims}:
        for at in m.places(index, 12):
            n = struct.unpack_from("<3f", m.blob, at)
            struct.pack_into("<3f", m.blob, at, *(-c for c in n))
    for index in {p["indices"] for p in prims}:  # all screens may share one list
        kind = {5123: "<H", 5125: "<I"}[m.doc["accessors"][index]["componentType"]]
        ats = m.places(index, struct.calcsize(kind))
        for i in range(0, len(ats), 3):
            b, c = (struct.unpack_from(kind, m.blob, ats[i + k])[0] for k in (1, 2))
            struct.pack_into(kind, m.blob, ats[i + 1], c)
            struct.pack_into(kind, m.blob, ats[i + 2], b)
    return len(prims)


def name_doors(m: Model) -> int:
    ways = {}
    for node in m.doc["nodes"]:
        raw = node.get("extras", {}).get("fahrgeschaeft_json")
        for way in json.loads(raw)["beweglich"] if raw else []:
            ways[way["teil"]] = way["weg"]
    meshes = {}
    count = 0
    for node in m.doc["nodes"]:
        name = node.get("name", "")
        if not name.startswith(DOOR):
            continue
        count += 1
        node["name"] = PREFIX + name
        node.setdefault("extras", {})["oeffnen_grad"] = ways[name][1]
        if abs(node.pop("rotation", [0, 0, 0, 1])[1]) < 0.7:
            continue
        old = node["mesh"]
        if old not in meshes:
            prims = []
            for prim in m.primitives(node):
                attributes = dict(prim["attributes"])
                for kind in ("POSITION", "NORMAL"):
                    attributes[kind] = m.turned(attributes[kind])
                prims.append(dict(prim, attributes=attributes))
            title = m.doc["meshes"][old].get("name", "tuer") + "_quer"
            m.doc["meshes"].append({"name": title, "primitives": prims})
            meshes[old] = len(m.doc["meshes"]) - 1
        node["mesh"] = meshes[old]
    return count


def end_at_canal(m: Model) -> int:
    count = 0
    for node in m.doc["nodes"]:
        extras = node.get("extras", {})
        plan = json.loads(extras.get(PLAN, "[]"))
        far = [p for p in plan if p[1] == BRIDGE[0]]
        for p in far:
            p[1] = BRIDGE[1]
        if far:
            extras[PLAN] = json.dumps(plan)
        count += len(far)
    return count


def main() -> None:
    for path in sys.argv[1:]:
        m = Model(path)
        done = (level_cornice(m), turn_screens(m), name_doors(m), end_at_canal(m))
        if any(done):
            m.save(path)
        text = "%s: %d points lowered, %d screens turned, %d doors named, %d corners moved"
        print(text % (path, *done))


if __name__ == "__main__":
    main()
