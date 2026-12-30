"""Packs the neon sign pictures into one atlas and writes the motif list for CityNeon.

Usage: uv run --with pillow python tools/dev/neon/signs_atlas.py <folder with liste.json>
       ... signs_atlas.py --add <folder>   keeps the atlas and puts the pictures of shops below it
"""

import json
import sys
from pathlib import Path

from PIL import Image

ATLAS = Path("assets/textures/neon/signs.png")
LIST = Path("resources/config/city_neon_signs.json")
SIZE = 2048
# Height with the pictures of the shops.
TALL = 2560
GAP = 2
# Group no model has: such a picture hangs only on the shops that name it (hausarten.json).
SHOPS_ONLY = ["hausart"]
# Plain dark panel behind lettering.
BLANK = {"name": "leer", "kind": "panel"}
BLANK_SIDE = 16
# In packing order: tall pictures first.
KINDS = {"hoch": "blade", "tafel": "board", "dach": "roof", "quer": "band"}
OLD_TOWNS = ["altstadt", "koreatown", "chinatown", "little_italy", "haeuser"]
CENTER = ["bahnhofsviertel", "kulturmeile", "stadtbauten"]
TOWERS = ["hochhaeuser", "wolkenkratzer"]
# House groups per use; an empty list means every house.
HOUSES = {
    "lokal": OLD_TOWNS + CENTER,
    "laden": OLD_TOWNS + CENTER,
    "hotel": TOWERS + CENTER,
    "buero": TOWERS + ["bahnhofsviertel", "stadtbauten", "industrie", "werkviertel", "hafen"],
}
# A picture lit over most of its area would burn out and hide its text, so it glows weaker.
FULL_SHARE = 0.5
FULL_LEVEL = 0.5
# How a dying letter behaves, in the order of the shader (0 = none).
DYING = ["", "flackern", "fast_tot", "traege"]


def level(picture: Image.Image) -> float:
    """Strength of the glow: 1, or FULL_LEVEL for a picture with a bright background."""
    lit = sum(max(p[:3]) > 128 and p[3] > 128 for p in picture.getdata())
    return FULL_LEVEL if lit > FULL_SHARE * picture.width * picture.height else 1.0


def save(atlas: Image.Image, motifs: list) -> None:
    atlas.save(ATLAS, optimize=True)
    lines = ",\n".join("\t" + json.dumps(m) for m in motifs)
    LIST.write_text(f"[\n{lines}\n]\n", encoding="utf-8")


def pack(folder: Path) -> None:
    atlas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    motifs = []
    x = y = row = 0
    entries = json.loads((folder / "liste.json").read_text(encoding="utf-8"))
    for entry in sorted(entries, key=lambda e: list(KINDS).index(e["art"])):
        picture = Image.open(folder / entry["datei"]).convert("RGBA")
        if x + picture.width > SIZE:
            x, y, row = 0, y + row + GAP, 0
        if y + picture.height > SIZE:
            sys.exit(f"atlas full at {entry['datei']}")
        atlas.paste(picture, (x, y))
        broken = entry.get("defekt")
        motifs.append(
            {
                "name": Path(entry["datei"]).stem,
                "kind": KINDS[entry["art"]],
                "houses": [] if entry["art"] == "tafel" else HOUSES.get(entry["fuer"], []),
                "rect": [x, y, picture.width, picture.height],
                "level": level(picture),
            }
            | ({"dying": [DYING.index(broken["art"]), *broken["feld"]]} if broken else {})
        )
        x += picture.width + GAP
        row = max(row, picture.height)
    save(atlas, motifs)
    print(f"{len(motifs)} signs, {y + row} of {SIZE} rows used")


def add(folder: Path) -> None:
    """Puts the pictures of `folder` below those in the atlas; what is there keeps its place."""
    motifs = json.loads(LIST.read_text(encoding="utf-8"))
    known = {m["name"] for m in motifs}
    old = Image.open(ATLAS).convert("RGBA")
    atlas = Image.new("RGBA", (SIZE, TALL), (0, 0, 0, 0))
    atlas.paste(old, (0, 0))
    y = max(m["rect"][1] + m["rect"][3] for m in motifs) + GAP
    x = row = 0
    entries = json.loads((folder / "liste.json").read_text(encoding="utf-8"))
    pictures = [
        (Path(e["datei"]).stem, KINDS[e["art"]], Image.open(folder / e["datei"]).convert("RGBA"))
        for e in sorted(entries, key=lambda e: list(KINDS).index(e["art"]))
    ]
    pictures.append((BLANK["name"], BLANK["kind"], blank()))
    for name, kind, picture in pictures:
        if name in known:
            sys.exit(f"{name} is in the atlas already")
        if x + picture.width > SIZE:
            x, y, row = 0, y + row + GAP, 0
        if y + picture.height > TALL:
            sys.exit(f"atlas full at {name}")
        atlas.paste(picture, (x, y))
        rect = [x, y, picture.width, picture.height]
        glow = level(picture)
        motifs.append(
            {"name": name, "kind": kind, "houses": SHOPS_ONLY, "rect": rect, "level": glow}
        )
        x += picture.width + GAP
        row = max(row, picture.height)
    save(atlas, motifs)
    print(f"{len(motifs)} signs, {y + row} of {TALL} rows used")


def blank() -> Image.Image:
    return Image.new("RGBA", (BLANK_SIDE, BLANK_SIDE), (9, 6, 18, 255))


if __name__ == "__main__":
    if sys.argv[1] == "--add":
        add(Path(sys.argv[2]))
    else:
        pack(Path(sys.argv[1]))
