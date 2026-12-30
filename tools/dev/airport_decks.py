#!/usr/bin/env python3
"""Floors and walls of the airport models outside their halls, on the server as well.

Usage: python3 tools/dev/airport_decks.py <collision folder> [<collision folder> ...]
Adds the airport to native/rust/src/decks/parking_decks.json (see parking_decks.py): paving, elevated
road, fence and mast as a whole, of the buildings what stands outside their halls (HALLS, the same
rectangles as in src/world/city/airport_models.gd) up to WALL_TOP. Floors come along only from
the modules and from the drive in front of the terminal.
"""
import json
import re
import struct
import sys
from pathlib import Path

import parking_decks as decks

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "src/world/city/airport_models.gd"
GROUPS = {"xxl_airfield_fire_station": "wachen", "xxl_parking_transit_hub": "parken"}
TERMINAL = "xxl_terminal_main"
CAR_PARK = "xxl_parking_transit_hub"
MACHINE = "props/parkscheinautomat"
# Ground floor of the car park (cm), which its collision mesh leaves to the terrain.
PLOT = [-3000, 0, -3025, -3000, 0, 2875, 3000, 0, 2875, -3000, 0, -3025, 3000, 0, 2875, 3000, 0, -3025]
# Nothing above this height (m) is in anybody's way outside a hall.
WALL_TOP = 3.0
MARGIN = 0.3


def halls() -> dict:
    """Model name -> x0, z0, x1, z1 of its hall."""
    text = SOURCE.read_text(encoding="utf-8")
    names = dict(re.findall(r'const (\w+) := "\w+/(\w+)"', text))
    out = {}
    for name, rect in re.findall(r"\t(\w+): Rect2\(([^)]*)\)", text):
        x, z, w, d = (float(v) for v in rect.split(","))
        out[names[name]] = (x, z, x + w, z + d)
    return out


def inside(t: list, hall: tuple) -> bool:
    x0, z0, x1, z1 = hall
    return all(x0 - MARGIN <= p[0] <= x1 + MARGIN and z0 - MARGIN <= p[2] <= z1 + MARGIN for p in t)


def part(name: str, tris: list, hall: tuple | None) -> dict:
    if hall is None:
        tris = [t for t in tris if max(p[1] for p in t) > 0 or min(p[1] for p in t) == max(p[1] for p in t)]
        return {"boden": decks.floors(tris), "waende": above_ground(decks.walls(tris)), "dinge": {}}
    front = [t for t in tris if name == TERMINAL and all(p[2] <= hall[1] + 0.5 for p in t)]
    outside = [t for t in tris if t not in front and not inside(t, hall) and min(p[1] for p in t) < WALL_TOP]
    solid = [t for t in outside if max(p[1] for p in t) > decks.STEP] + front
    return {"boden": decks.floors(front), "waende": decks.walls(solid), "dinge": {}}


def above_ground(walls: list) -> list:
    """Without the edges of paving that reach into the ground (six numbers per wall, top last)."""
    rows = [walls[i : i + 6] for i in range(0, len(walls), 6)]
    return [v for row in rows if row[5] > 0 for v in row]


def machines(name: str) -> dict:
    """The ticket machines of the car park, which are parts of its shell."""
    data = (ROOT / f"assets/models/parken/{name}.glb").read_bytes()
    nodes = json.loads(data[20 : 20 + struct.unpack("<I", data[12:16])[0]])["nodes"]
    raw = next(n["extras"]["anker_json"] for n in nodes if "anker_json" in n.get("extras", {}))
    at = {k: v for k, v in json.loads(raw).items() if k.startswith("automat_")}
    turn = {"automat_einfahrt": 270, "automat_ausfahrt": 90}
    return {MACHINE: [n for k, p in at.items() for n in (*(round(v * 100) for v in p), turn[k])]}


def main() -> None:
    known = json.loads(decks.OUT.read_text())
    rooms = halls()
    for folder in sys.argv[1:]:
        for path in sorted(Path(folder).glob("xxl_*_kollision.glb")):
            name = path.stem.removesuffix("_kollision")
            key = f"{GROUPS.get(name, 'flughafen')}/{name}"
            known[key] = part(name, decks.read(path), rooms.get(name))
            if name == CAR_PARK:
                known[key]["dinge"] = machines(name)
                known[key]["boden"] += PLOT
            print(f"{key}: {len(known[key]['boden']) // 9} floor triangles, {len(known[key]['waende']) // 6} walls")
    lines = [f" {json.dumps(k)}: {json.dumps(v, separators=(',', ':'))}" for k, v in known.items()]
    decks.OUT.write_text("{\n" + ",\n".join(lines) + "\n}\n")


if __name__ == "__main__":
    main()
