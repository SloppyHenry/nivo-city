"""Draws the letters of the shop signs into one atlas and writes their measures (ShopSigns).

Usage: uv run --with pillow python tools/dev/neon/letters_atlas.py
"""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FONT = Path("assets/fonts/IBMPlexSans-Medium.ttf")
ATLAS = Path("assets/textures/neon/letters.png")
LIST = Path("resources/config/neon_letters.json")
SIZE = (1024, 1024)
EM = 60
GAP = 6
PRINTABLE = [chr(c) for c in range(33, 127)] + [chr(c) for c in range(0xA1, 0x180) if c != 0xAD]
CHARS = PRINTABLE + list("–—’‘“”„…•€ŠšŽžȘșȚț")


def main() -> None:
    font = ImageFont.truetype(FONT, EM)
    ascent, _ = font.getmetrics()
    missing = font.getmask("\U000f0000").getbbox(), font.getlength("\U000f0000")
    atlas = Image.new("L", SIZE, 0)
    draw = ImageDraw.Draw(atlas)
    glyphs = {" ": [0, 0, 0, 0, 0, 0, round(font.getlength(" "), 2)]}
    x = y = row = GAP
    for char in dict.fromkeys(CHARS):
        if (font.getmask(char).getbbox(), font.getlength(char)) == missing:
            continue
        left, top, right, bottom = font.getbbox(char)
        wide, high = int(right - left) + 2, int(bottom - top) + 2
        if x + wide + GAP > SIZE[0]:
            x, y, row = GAP, y + row + GAP, 0
        if y + high + GAP > SIZE[1]:
            raise SystemExit(f"atlas full at {char}")
        draw.text((x - left + 1, y - top + 1), char, font=font, fill=255)
        # Place in the atlas, distance from the pen (right, up from the baseline), advance.
        up = ascent - top + 1
        glyphs[char] = [x, y, wide, high, left - 1, up, round(font.getlength(char), 2)]
        x += wide + GAP
        row = max(row, high)
    atlas.save(ATLAS, optimize=True)
    lines = ",\n".join(f"\t\t{json.dumps(c, ensure_ascii=False)}: {g}" for c, g in glyphs.items())
    head = f'{{\n\t"size": {list(SIZE)},\n\t"em": {EM},\n\t"glyphs": {{\n'
    LIST.write_text(f"{head}{lines}\n\t}}\n}}\n", encoding="utf-8")
    print(f"{len(glyphs)} letters, {y + row} of {SIZE[1]} rows used")


if __name__ == "__main__":
    main()
