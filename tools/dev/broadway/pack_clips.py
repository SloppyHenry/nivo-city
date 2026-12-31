"""Packs the Broadway spots for the game: index pictures plus one shared table of colours.

    uv run --no-project --with numpy --with pillow python tools/dev/broadway/pack_clips.py <folder>

<folder> holds `liste.json` and the pictures it names. Written to assets/textures/broadway/:
clip_<channel>_<n>.png (index sheet, 8 x 15 frames), stills.png (one frame per spot),
lettering.png (three layouts per spot), palette.png (a row per clip, then a row per lettering;
the last column is the ground colour) and ticker_<colour>.png. The layout is that of
`src/world/city/broadway/bildschirm.gdshader`.
"""

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path("assets/textures/broadway")
CHANNELS = ["nudeln", "flasche", "gesicht", "kino", "kurse", "wellen", "planet", "rabatt"]
CHANNELS += ["turnschuh", "parfuem", "show", "konzert", "auto", "burger", "spiel", "stadt"]
COLOURS = 32
FRAME = (192, 112)
STILL = 60
STILL_COLUMNS = 4
# Lettering cell of a spot: band at the left, upright and across at the right.
CELL = (452, 212)
PLACES = {"band": (0, 0), "hoch": (260, 0), "quer": (260, 168)}


def indexed(picture: Image.Image, table: list) -> np.ndarray:
    """Index picture; new colours are appended to the table."""
    rgb = np.asarray(picture.convert("RGB")).astype(np.uint32)
    code = rgb[..., 0] << 16 | rgb[..., 1] << 8 | rgb[..., 2]
    values, inverse = np.unique(code, return_inverse=True)
    places = []
    for value in values.tolist():
        if value not in table:
            table.append(value)
        places.append(table.index(value))
    assert len(table) < COLOURS, f"{len(table)} colours"
    return np.array(places, np.uint8)[inverse].reshape(code.shape)


def row(table: list, ground: str) -> list:
    full = table + [0] * (COLOURS - 1 - len(table)) + [int(ground.lstrip("#"), 16)]
    return [[v >> 16, v >> 8 & 255, v & 255] for v in full]


def main(folder: Path) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    listing = json.loads((folder / "liste.json").read_text())
    spots = [(c, n, s) for c in CHANNELS for n, s in enumerate(listing["kanaele"][c], 1)]
    w, h = FRAME
    stills = np.zeros((h * -(-len(spots) // STILL_COLUMNS), w * STILL_COLUMNS), np.uint8)
    letters = np.zeros((CELL[1] * len(spots) // 2, CELL[0] * 2), np.uint8)
    clip_rows, letter_rows = [], []
    for i, (channel, n, spot) in enumerate(spots):
        table: list = []
        sheet = indexed(Image.open(folder / spot["bild"]["datei"]), table)
        Image.fromarray(sheet).save(OUT / f"clip_{channel}_{n}.png", optimize=True)
        columns = spot["bild"]["columns"]
        x, y = STILL % columns * w, STILL // columns * h
        sx, sy = i % STILL_COLUMNS * w, i // STILL_COLUMNS * h
        stills[sy : sy + h, sx : sx + w] = sheet[y : y + h, x : x + w]
        clip_rows.append(row(table, spot["grund"]))
        table = []
        for form, (px, py) in PLACES.items():
            text = indexed(Image.open(folder / spot["schrift"][form]["datei"]), table)
            ty, tx = i // 2 * CELL[1] + py, i % 2 * CELL[0] + px
            letters[ty : ty + text.shape[0], tx : tx + text.shape[1]] = text
        tall = Image.open(folder / spot["schrift"]["hoch"]["datei"]).height
        assert tall <= PLACES["quer"][1], spot["titel"]
        if tall != 116:
            print(f"BroadwayScreens.UPRIGHT: {channel} {n} = {tall}")
        letter_rows.append(row(table, spot["grund"]))
    Image.fromarray(stills).save(OUT / "stills.png", optimize=True)
    Image.fromarray(letters).save(OUT / "lettering.png", optimize=True)
    palette = np.array(clip_rows + letter_rows, np.uint8)
    Image.fromarray(palette).save(OUT / "palette.png", optimize=True)
    for colour in listing["laufschriften"]:
        text = Image.open(folder / listing["laufschriften"][colour]["datei"]).convert("RGB")
        text.save(OUT / f"ticker_{colour}.png", optimize=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
