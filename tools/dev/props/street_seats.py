"""Writes the seats of the street furniture from the models' `sitzplaetze_json` extras.

The game and the server read the table instead of opening the models ([BuildingPlaces]).
Run from the project folder: python3 tools/dev/props/street_seats.py
"""

import json
import pathlib
import struct

OUT = pathlib.Path("resources/world/sitzplaetze_strasse.json")
MODELS = pathlib.Path("assets/models")
# Boats and swings move and are handled elsewhere.
NAMES = ("parkbank", "baumbank", "picknicktisch", "bushaltestelle")


def extras_of(path: pathlib.Path) -> str:
    with path.open("rb") as handle:
        handle.read(12)
        length, _ = struct.unpack("<II", handle.read(8))
        data = json.loads(handle.read(length))
    for node in data.get("nodes", []) + data.get("scenes", []):
        found = node.get("extras", {}).get("sitzplaetze_json")
        if found:
            return found
    return ""


def seats(text: str) -> list:
    """[kind, x, height, z, degrees, floor] in Godot coordinates, see BuildingPlaces."""
    rows = []
    for x, y, z, *turn in json.loads(text):
        row = [0, round(x, 2), round(z, 2), round(-y, 2), round(turn[0] if turn else 0.0, 2), 0]
        rows.append(row)
    return rows


def main() -> None:
    table = {}
    for path in sorted(MODELS.glob("*/*.glb")):
        if path.stem.startswith(NAMES) and (text := extras_of(path)):
            table[f"{path.parent.name}/{path.stem}"] = json.dumps(seats(text), separators=(",", ":"))
    OUT.write_text(json.dumps(table, indent="\t") + "\n")
    print(f"{OUT}: {len(table)} models")


if __name__ == "__main__":
    main()
