"""Packs the neon sign pictures into one atlas and writes the motif list for CityNeon.

Usage: uv run --with pillow python tools/dev/neon/signs_atlas.py <folder with liste.json>
"""

import json
import sys
from pathlib import Path

from PIL import Image

ATLAS = Path("assets/textures/neon/signs.png")
LIST = Path("resources/config/city_neon_signs.json")
SIZE = 2048
GAP = 2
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
    atlas.save(ATLAS, optimize=True)
    lines = ",\n".join("\t" + json.dumps(m) for m in motifs)
    LIST.write_text(f"[\n{lines}\n]\n", encoding="utf-8")
    print(f"{len(motifs)} signs, {y + row} of {SIZE} rows used")


if __name__ == "__main__":
    pack(Path(sys.argv[1]))
