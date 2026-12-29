#!/usr/bin/env python3
"""Gives plain colours inside finished models a tile in their own colour (see surfaces.py).

    python3 tools/dev/house_tiles.py

`house_tiles.json`: per model folder {tile: [colours]}. A surface "vx_<colour>" of a room, a moving
part or a piece of furniture becomes "vx_<colour>__<tile>" and gets UVs in tiles, laid from the
six sides like a box; heights count from the floor of the model. Outside walls get theirs from
tools/facades/assign.py. Small surfaces (`MIN_M2`) stay plain: each tile is a draw call. Run it
again after a new export of a model; what has its tile stays. Afterwards: import, labels.py.
"""

import json
import struct
from array import array
from pathlib import Path

import surfaces

REPO = Path(__file__).resolve().parents[2]
MODELS = REPO / "assets/models"
# Metres of a tile that is not 2 x 2 m.
SIZES = {"moebel_blech_lack": 1.0, "moebel_stahl_gebuerstet": 0.5, "moebel_holz_ruhig": 1.0, "moebel_stoff_fein": 0.5}
SKIP = ("_aussen", "_mitte", "_fern", "_schnee")
MIN_M2 = {"house": 6.0, "innen": 0.4}


def split(data: bytes) -> tuple[dict, bytes]:
    n = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20 : 20 + n]), data[28 + n :]


def join(gltf: dict, blob: bytes) -> bytes:
    blob += b"\0" * (-len(blob) % 4)
    gltf["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    head = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
    return head + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob


def values(gltf: dict, blob: bytes, index: int) -> array:
    a = gltf["accessors"][index]
    view = gltf["bufferViews"][a["bufferView"]]
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    kind = {5126: "f", 5125: "I", 5123: "H"}[a["componentType"]]
    out = array(kind)
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
    out.frombytes(blob[start : start + a["count"] * width * out.itemsize])
    return out


def area(points: array, corners: array) -> float:
    out = 0.0
    for k in range(0, len(corners), 3):
        a, b, c = (corners[k + i] * 3 for i in range(3))
        u = [points[b + i] - points[a + i] for i in range(3)]
        v = [points[c + i] - points[a + i] for i in range(3)]
        x = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        out += 0.5 * sum(q * q for q in x) ** 0.5
    return out


def box_uvs(points: array, normals: array, at: list, size: float) -> array:
    out = array("f")
    for i in range(0, len(points), 3):
        x, y, z = (points[i + k] + at[k] for k in range(3))
        n = [abs(normals[i + k]) for k in range(3)]
        if n[1] >= n[0] and n[1] >= n[2]:
            out.extend((x / size, z / size))
        else:
            out.extend(((z if n[0] > n[2] else x) / size, -y / size))
    return out


def material(gltf: dict, index: int, name: str) -> int:
    for i, m in enumerate(gltf["materials"]):
        if m["name"] == name:
            return i
    gltf["materials"].append(gltf["materials"][index] | {"name": name})
    return len(gltf["materials"]) - 1


def dress(path: Path, tiles: dict[str, str], least: float) -> int:
    gltf, blob = split(path.read_bytes())
    todo = {}
    for node in gltf["nodes"]:
        if "mesh" not in node or node["name"].endswith(SKIP):
            continue
        for p in gltf["meshes"][node["mesh"]]["primitives"]:
            name = gltf["materials"][p["material"]]["name"]
            if name in tiles:
                points = values(gltf, blob, p["attributes"]["POSITION"])
                m2 = area(points, values(gltf, blob, p["indices"]))
                todo.setdefault(name, []).append((m2, p, points, node.get("translation", [0, 0, 0])))
    count = 0
    for name, parts in todo.items():
        if sum(p[0] for p in parts) < least:
            continue
        size = SIZES.get(tiles[name], 2.0)
        for _, p, points, at in parts:
            uvs = box_uvs(points, values(gltf, blob, p["attributes"]["NORMAL"]), at, size)
            blob += b"\0" * (-len(blob) % 4)
            gltf["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(uvs) * 4})
            blob += uvs.tobytes()
            view = len(gltf["bufferViews"]) - 1
            gltf["accessors"].append({"bufferView": view, "componentType": 5126, "count": len(uvs) // 2, "type": "VEC2"})
            p["attributes"]["TEXCOORD_0"] = len(gltf["accessors"]) - 1
            p["material"] = material(gltf, p["material"], f"{name}__{tiles[name]}")
            count += 1
    if count:
        path.write_bytes(join(gltf, blob))
    return count


def main() -> None:
    for folder, wish in json.loads(Path(__file__).with_suffix(".json").read_text()).items():
        tiles = {"vx_" + c: tile for tile, colours in wish.items() for c in colours}
        for name in tiles:
            assert surfaces.TINTED.fullmatch(f"{name}__{tiles[name]}"), name
        least = MIN_M2["innen" if folder.startswith("innen/") else "house"]
        for path in sorted((MODELS / folder).glob("*.glb")):
            print(folder, path.stem, dress(path, tiles, least))


if __name__ == "__main__":
    main()
