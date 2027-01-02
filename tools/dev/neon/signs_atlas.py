"""Packs the neon sign pictures into one atlas and writes the motif list for CityNeon.

Usage: uv run --with pillow python tools/dev/neon/signs_atlas.py <folder with liste.json>
       ... signs_atlas.py --add <folder>   keeps the atlas and puts the pictures of shops into free places
"""

import json
import sys
from pathlib import Path

from PIL import Image

ATLAS = Path("assets/textures/neon/signs.png")
LIST = Path("resources/config/city_neon_signs.json")
SIZE = 2048
# Height with the pictures of the shops and special buildings.
TALL = 4096
GAP = 2
# Plain dark panel behind lettering.
BLANK = {"name": "leer", "kind": "panel"}
BLANK_SIDE = 16
# In packing order: tall pictures first.
KINDS = {"hoch": "blade", "tafel": "board", "dach": "roof", "quer": "band"}
CENTER = ["bahnhofsviertel", "kulturmeile", "stadtbauten"]
TOWERS = ["hochhaeuser", "wolkenkratzer"]
# House groups of the letters on roofs per use. Signs on walls follow from the house
# (hausarten.json), billboards hang everywhere.
HOUSES = {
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
                "rect": [x, y, picture.width, picture.height],
                "level": level(picture),
            }
            | ({"houses": HOUSES.get(entry["fuer"], [])} if entry["art"] == "dach" else {})
            | ({"dying": [DYING.index(broken["art"]), *broken["feld"]]} if broken else {})
        )
        x += picture.width + GAP
        row = max(row, picture.height)
    save(atlas, motifs)
    print(f"{len(motifs)} signs, {y + row} of {SIZE} rows used")


def add(folder: Path) -> None:
    """Puts the pictures of `folder` into free places; what is in the atlas keeps its own."""
    motifs = json.loads(LIST.read_text(encoding="utf-8"))
    known = {m["name"] for m in motifs}
    old = Image.open(ATLAS).convert("RGBA")
    atlas = Image.new("RGBA", (SIZE, TALL), (0, 0, 0, 0))
    atlas.paste(old, (0, 0))
    entries = json.loads((folder / "liste.json").read_text(encoding="utf-8"))
    pictures = [
        (Path(e["datei"]).stem, KINDS[e["art"]], Image.open(folder / e["datei"]).convert("RGBA"))
        for e in sorted(entries, key=lambda e: list(KINDS).index(e["art"]))
    ]
    if BLANK["name"] not in known:
        pictures.append((BLANK["name"], BLANK["kind"], blank()))
    for name, kind, picture in pictures:
        if name in known:
            sys.exit(f"{name} is in the atlas already")
        place = free([m["rect"] for m in motifs], picture.width, picture.height)
        if place is None:
            sys.exit(f"atlas full at {name}")
        x, y = place
        atlas.paste(picture, (x, y))
        rect = [x, y, picture.width, picture.height]
        glow = level(picture)
        motifs.append({"name": name, "kind": kind, "rect": rect, "level": glow})
    save(atlas, motifs)
    rows = max(m["rect"][1] + m["rect"][3] for m in motifs)
    print(f"{len(motifs)} signs, {rows} of {TALL} rows used")


def free(taken: list, wide: int, high: int) -> tuple[int, int] | None:
    """Topmost, then leftmost place for a picture that keeps GAP to all `taken` ones."""
    for y in sorted({0} | {r[1] + r[3] + GAP for r in taken}):
        for x in sorted({0} | {r[0] + r[2] + GAP for r in taken}):
            if x + wide <= SIZE and y + high <= TALL and not any(
                x < r[0] + r[2] + GAP
                and r[0] < x + wide + GAP
                and y < r[1] + r[3] + GAP
                and r[1] < y + high + GAP
                for r in taken
            ):
                return x, y
    return None


def blank() -> Image.Image:
    return Image.new("RGBA", (BLANK_SIDE, BLANK_SIDE), (9, 6, 18, 255))


if __name__ == "__main__":
    if sys.argv[1] == "--add":
        add(Path(sys.argv[2]))
    else:
        pack(Path(sys.argv[1]))
