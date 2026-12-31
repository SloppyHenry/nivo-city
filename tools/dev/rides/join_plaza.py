#!/usr/bin/env python3
"""Puts a ride and its plaza into one model, so that the map editor places them as one piece.

python3 tools/dev/rides/join_plaza.py <ride.glb> <plaza.glb> <out.glb>

Both share their origin and axes. The nodes of the plaza are hung below the root of the ride, its
equal materials become one, and its `extras` are added to those of the ride; its
outline becomes the footprint of both.
"""

import json
import struct
import sys
from pathlib import Path


def read(path: Path) -> tuple[dict, bytes]:
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20 : 20 + size]), raw[20 + size + 8 :]


def write(path: Path, data: dict, blob: bytes) -> None:
    text = json.dumps(data, separators=(",", ":"), ensure_ascii=False).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    head = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
    path.write_bytes(
        head + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob
    )


def material_map(ride: dict, plaza: dict) -> list[int]:
    names = [m.get("name") for m in ride["materials"]]
    out = []
    for m in plaza["materials"]:
        if m.get("name") not in names:
            names.append(m.get("name"))
            ride["materials"].append(m)
        out.append(names.index(m.get("name")))
    return out


def join(ride: dict, blob: bytes, plaza: dict, more: bytes) -> bytes:
    if plaza.get("textures") or plaza.get("images"):
        sys.exit("the plaza has pictures of its own")
    blob += b"\0" * (-len(blob) % 4)
    start = {k: len(ride[k]) for k in ("nodes", "meshes", "accessors", "bufferViews")}
    look = material_map(ride, plaza)
    for v in plaza["bufferViews"]:
        ride["bufferViews"].append(v | {"byteOffset": v.get("byteOffset", 0) + len(blob)})
    for a in plaza["accessors"]:
        ride["accessors"].append(a | {"bufferView": a["bufferView"] + start["bufferViews"]})
    for m in plaza["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: v + start["accessors"] for k, v in p["attributes"].items()}
            p["indices"] += start["accessors"]
            p["material"] = look[p["material"]]
        ride["meshes"].append(m)
    for n in plaza["nodes"]:
        if "mesh" in n:
            n["mesh"] += start["meshes"]
        if "children" in n:
            n["children"] = [c + start["nodes"] for c in n["children"]]
        ride["nodes"].append(n)
    root = ride["nodes"][ride["scenes"][0]["nodes"][0]]
    for i in plaza["scenes"][0]["nodes"]:
        top = ride["nodes"][i + start["nodes"]]
        root["children"].append(i + start["nodes"])
        root["extras"] |= {k: v for k, v in top.pop("extras", {}).items() if k not in root["extras"]}
    outline = json.loads(root["extras"].get("ufer_json", "{}")).get("umriss")
    if outline:
        root["extras"]["grundriss_json"] = json.dumps(outline)
    blob += more
    ride["buffers"] = [{"byteLength": len(blob)}]
    return blob


def main() -> None:
    ride, blob = read(Path(sys.argv[1]))
    plaza, more = read(Path(sys.argv[2]))
    write(Path(sys.argv[3]), ride, join(ride, blob, plaza, more))


if __name__ == "__main__":
    main()
