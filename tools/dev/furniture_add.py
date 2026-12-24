#!/usr/bin/env python3
"""Take furniture of a Blender package into the apartment editor.

furniture_add.py --source <folder> <package> <list.json>

<list.json>: {"<piece>": {"name", "kategorie", "untergruppe", "stil", "preis"}, …}; "ablage" is
the height of the top (m) if the model is higher (lamp or books on it); "ersetzt": "<id>" puts
the model in the place of a piece of the catalog, which keeps its id, name and price, so stored
homes stay whole. Per piece the GLB is copied (sync_assets.py), and size, mounting and colour
zones are read from its extras. Pieces without a finished GLB are named and left out.
Afterwards: import, furniture_thumbs.gd for the pictures, build the native library.
"""

import argparse
import json
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sync_assets  # noqa: E402

CATALOG = sync_assets.REPO / "native/rust/src/leben/wohnungsmoebel_katalog.json"
ZONES = sync_assets.REPO / "resources/interiors/farbzonen.json"
GROUP = "innen/wohnungsmoebel"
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
    return "wand" if extras.get("montage") == "wand" else "boden"


def entry(piece: str, row: dict, extras: dict) -> dict:
    out = {"id": piece, **{k: row[k] for k in FIELDS}}
    for key in ("breite", "tiefe", "hoehe"):
        out[key] = round(float(extras[f"{key}_m"]), 2)
    out["montage"] = row.get("montage", mounting(piece, extras))
    out["ordner"] = "wohnungsmoebel"
    if "ablage" in row:
        out["ablage"] = row["ablage"]
    return out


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
        glb = sync_assets.source_path(args.source, args.package, f"{piece}.glb")
        if not glb.is_file():
            print(f"not finished yet: {piece}")
            continue
        old = row.get("ersetzt", "")
        if old and old != piece:
            print(f"{piece}: the model for {old} has to be exported as {old}.glb (node names)")
            return 1
        if piece in catalog and not old and row.get("name") != catalog[piece]["name"]:
            print(f"{piece} is in the catalog already")
            return 1
        extras = extras_of(glb)
        base = catalog[piece] if old else row
        catalog[piece] = entry(piece, base, extras)
        if "farbzonen_json" in extras:
            zones[piece] = json.loads(extras["farbzonen_json"])
        if sync_assets.cmd_add(args.package, [f"{piece}.glb"], args.source, GROUP, None):
            return 1
    write(CATALOG, [catalog[k] for k in sorted(catalog)], 2)
    write(ZONES, dict(sorted(zones.items())), None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
