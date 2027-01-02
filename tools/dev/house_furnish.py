#!/usr/bin/env python3
"""More furniture for finished houses, written into the lists of their models.

    python3 tools/dev/house_furnish.py

`house_furnish.json`: per house `teile` [piece, x, y, z, degrees, picture] on the ground floor
(axes of the model file: y to the street, a piece at 0 degrees looks to +y) and `gaeste` [kind,
x, y, degrees] for people who stand (`steh`) or sit in an armchair (`sofa`). Only the lists in
the extras change, never the geometry. `etage` says which floor the pieces belong to (-1 = below
the street, 0 without it) and `sitze` [x, y, z of the cushion, degrees] where people may sit
down on the new pieces, `liegen` the same for beds. `weg` [piece, floor, x, y] takes a piece of the model out of the list,
with the seats and beds on it (or up to a fifth number in m away: both places of a double
bed), to leave room for furniture of the owner. `anker` {name: [x, y, z]}
moves named places (axes of the game). `weitere` holds more wishes of this kind, one per floor.
A house without `nachtleben_json` has no `gaeste`. Run it again after a new export of a model:
entries that are there already stay single. Afterwards: import, tools/dev/karten/nachtleben_punkte.gd.
"""

import json
import struct
from math import dist
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
FLOOR = 0.25
STANDING = ["stehen_trinken-loop"]


def guest(kind: str, x: float, y: float, turn: float, like: dict | None) -> dict:
    seat = kind == "sofa"
    return {
        "art": kind,
        "x": x,
        "y": y,
        "z": FLOOR + (0.42 if seat else 0.0),
        "rot": turn,
        "clips": ["sofa_sitzen-loop"] if seat else (like or {}).get("clips", STANDING),
        "figur_z": FLOOR,
        "etage": 0,
    }


def clear(extras: dict, gone: list) -> None:
    """Takes the pieces `gone` out of the lists; what is not there (any more) changes nothing."""
    if not gone:
        return
    pieces = json.loads(extras["einrichtung_json"])
    seats = json.loads(extras["plaetze_json"])
    for piece, floor, x, y, *around in gone:
        near = around[0] if around else 0.0
        kind = pieces["teile"].index(piece)
        pieces["orte"] = [o for o in pieces["orte"] if o[:4] != [kind, floor, x, y]]
        seats = [s for s in seats if s["e"] != floor or dist((s["x"], s["y"]), (x, y)) > near]
    extras["einrichtung_json"] = json.dumps(pieces, ensure_ascii=False)
    extras["plaetze_json"] = json.dumps(seats, ensure_ascii=False, separators=(",", ":"))


def furnish(extras: dict, wish: dict) -> None:
    extras.setdefault("einrichtung_json", '{"teile": [], "orte": []}')  # a house that had none
    extras.setdefault("plaetze_json", "[]")
    clear(extras, wish.get("weg", []))
    level = wish.get("etage", 0)
    pieces = json.loads(extras["einrichtung_json"])
    for piece, x, y, z, turn, *picture in wish.get("teile", []):
        if piece not in pieces["teile"]:
            pieces["teile"].append(piece)
        row = [pieces["teile"].index(piece), level, x, y, z, float(turn), *picture]
        if row not in pieces["orte"]:
            pieces["orte"].append(row)
    extras["einrichtung_json"] = json.dumps(pieces, ensure_ascii=False)
    if wish.get("anker"):
        places = json.loads(extras["anker_json"]) | wish["anker"]
        extras["anker_json"] = json.dumps(places, ensure_ascii=False)
    seats = json.loads(extras["plaetze_json"])
    for kind, places in (("sitz", "sitze"), ("liege", "liegen")):
        for x, y, z, turn in wish.get(places, []):
            seat = {"art": kind, "e": level, "x": x, "y": y, "z": z, "grad": float(turn)}
            if seat not in seats:
                seats.append(seat)
    extras["plaetze_json"] = json.dumps(seats, ensure_ascii=False, separators=(",", ":"))
    if wish.get("gaeste"):
        invite(extras, wish, seats)


def invite(extras: dict, wish: dict, seats: list) -> None:
    night = json.loads(extras["nachtleben_json"])
    like = next((g for g in night["aussen"] if g["art"] == "steh"), None)
    for kind, x, y, turn in wish["gaeste"]:
        person = guest(kind, x, y, turn, like)
        if person in night["innen"]:
            continue
        night["innen"].append(person)
        if kind == "sofa":
            night["plaetze_innen"] += 1
            z = round(FLOOR + 0.425, 3)
            seats.append({"art": "sitz", "e": 0, "x": x, "y": y, "z": z, "grad": float(turn)})
    extras["nachtleben_json"] = json.dumps(night, ensure_ascii=False)
    extras["plaetze_json"] = json.dumps(seats, ensure_ascii=False, separators=(",", ":"))


def rewrite(path: Path, wish: dict) -> None:
    data = path.read_bytes()
    length = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20 : 20 + length])
    extras = next(n for n in gltf["nodes"] if n["name"] == path.stem)["extras"]
    for level in [wish, *wish.get("weitere", [])]:
        furnish(extras, level)
    text = json.dumps(gltf, ensure_ascii=False, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    rest = data[20 + length :]
    head = struct.pack("<4sII", b"glTF", 2, 20 + len(text) + len(rest))
    path.write_bytes(head + struct.pack("<I4s", len(text), b"JSON") + text + rest)


if __name__ == "__main__":
    wishes = json.loads(Path(__file__).with_suffix(".json").read_text())
    for house, wish in wishes.items():
        rewrite(REPO / "assets/models" / f"{house}.glb", wish)
        print(house, len(wish.get("teile", [])), "pieces,", len(wish.get("gaeste", [])), "people")
