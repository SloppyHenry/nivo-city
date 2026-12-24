#!/usr/bin/env python3
"""Take furniture of a Blender package into the apartment editor.

furniture_add.py --source <folder> <package> <list.json>

<list.json>: {"<piece>": {"name", "kategorie", "untergruppe", "stil", "preis"}, …}; "ablage" is
the height of the top (m) if the model is higher (lamp or books on it), -1 if nothing may stand
on it; "aufstellbar": true lets it stand on tables, "montage" overrules the model. "ersetzt": "<id>" puts
the model in the place of a piece of the catalog, which keeps its id, name and price, so stored
homes stay whole. Per piece the GLB is copied (sync_assets.py) unless other buildings have it
already ("ordner" then names their folder), mounting and colour zones are read from its extras,
size and place of the origin ("versatz") are measured. Pieces without a finished GLB are named
and left out. <package> "-": every row names its own ("paket").
Afterwards: import, furniture_thumbs.gd for the pictures, build the native library.
"""

import argparse
import json
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import furniture_parts
import sync_assets

CATALOG = sync_assets.REPO / "native/rust/src/leben/wohnungsmoebel_katalog.json"
ZONES = sync_assets.REPO / "resources/interiors/farbzonen.json"
GROUP = "innen/wohnungsmoebel"
# An origin this close (m) to the middle of the footprint counts as there.
NEAR_ORIGIN = 0.03
FIELDS = ("name", "kategorie", "untergruppe", "stil", "preis")


def extras_of(glb: Path) -> dict:
    """All extras of the GLB's nodes, those of the piece itself last."""
    data = glb.read_bytes()
    length = struct.unpack("<I", data[12:16])[0]
    nodes = json.loads(data[20 : 20 + length]).get("nodes", [])
    out: dict = {}
    for node in sorted(nodes, key=lambda n: "prop" in n.get("extras", {})):
        out.update(node.get("extras", {}))
    return out


def mounting(piece: str, extras: dict) -> str:
    if piece.startswith("teppich"):
        return "teppich"
    kind = extras.get("montage")
    return kind if kind in ("wand", "decke") else "boden"


def bounds(glb: Path) -> tuple[list, list]:
    """Lowest and highest corner of the near model."""
    gltf = furniture_parts.read(glb)
    nodes, spots = gltf["nodes"], []

    def corners(index: int) -> list:
        node = nodes[index]
        if node.get("name", "").endswith("_fern"):
            return []
        turn, scale = node.get("rotation", [0, 0, 0, 1]), node.get("scale", [1, 1, 1])
        at = node.get("translation", [0, 0, 0])
        own = furniture_parts.box(gltf, node)
        out = [[own[i >> k & 1][k] for k in range(3)] for i in range(8)] if own else []
        for child in node.get("children", []):
            for c in corners(child):
                spot = furniture_parts.rotated(turn, [c[k] * scale[k] for k in range(3)])
                out.append([spot[k] + at[k] for k in range(3)])
        return out

    for root in gltf["scenes"][gltf.get("scene", 0)]["nodes"]:
        spots += corners(root)
    return [min(s[k] for s in spots) for k in range(3)], [max(s[k] for s in spots) for k in range(3)]


def entry(piece: str, row: dict, extras: dict, glb: Path) -> dict:
    out = {"id": piece, **{k: row[k] for k in FIELDS}}
    low, high = bounds(glb)
    for key, axis in (("breite", 0), ("tiefe", 2), ("hoehe", 1)):
        out[key] = max(round(high[axis] - low[axis], 2), 0.01)
    out["montage"] = row.get("montage", mounting(piece, extras))
    out["ordner"] = glb.parent.name
    for key in ("ablage", "aufstellbar"):
        if key in row:
            out[key] = row[key]
    end = high[1] if out["montage"] == "decke" else low[1]
    spot = [(low[0] + high[0]) / 2, end, (low[2] + high[2]) / 2]
    if max(abs(v) for v in spot) > NEAR_ORIGIN:
        out["versatz"] = [round(v, 3) for v in spot]
    return out


def in_game(piece: str) -> Path | None:
    """The model where the game has it already, best among the furniture of homes."""
    found = sorted((sync_assets.REPO / "assets/models/innen").glob(f"*/{piece}.glb"))
    homes = [p for p in found if p.parent.name == "wohnungsmoebel"]
    return (homes or found or [None])[0]


def write(path: Path, data: object, indent: int | None) -> None:
    path.write_text(json.dumps(data, ensure_ascii=False, indent=indent), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=sync_assets.DEFAULT_SOURCE)
    parser.add_argument("package")
    parser.add_argument("list", type=Path)
    args = parser.parse_args()
    rows = json.loads(args.list.read_text(encoding="utf-8"))
    catalog = {m["id"]: m for m in json.loads(CATALOG.read_text(encoding="utf-8"))}
    zones = json.loads(ZONES.read_text(encoding="utf-8"))
    for piece, row in rows.items():
        package = row["paket"] if args.package == "-" else args.package
        old = row.get("ersetzt", "")
        shared = None if old else in_game(piece)
        glb = shared or sync_assets.source_path(args.source, package, f"{piece}.glb")
        if not glb.is_file():
            print(f"not finished yet: {piece}")
            continue
        if old and old != piece:
            print(f"{piece}: the model for {old} has to be exported as {old}.glb (node names)")
            return 1
        if piece in catalog and not old and row.get("name") != catalog[piece]["name"]:
            print(f"{piece} is in the catalog already")
            return 1
        extras = extras_of(glb)
        base = catalog[piece] if old else row
        catalog[piece] = entry(piece, base, extras, glb)
        if "farbzonen_json" in extras:
            zones[piece] = json.loads(extras["farbzonen_json"])
        if shared:
            continue
        catalog[piece]["ordner"] = GROUP.split("/")[1]
        if sync_assets.cmd_add(package, [f"{piece}.glb"], args.source, GROUP, None):
            return 1
    write(CATALOG, [catalog[k] for k in sorted(catalog)], 2)
    write(ZONES, dict(sorted(zones.items())), None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
