#!/usr/bin/env python3
"""Puts the drawn vinyls into one atlas for the game.

Usage: vinyls.py <folder with liste.json and the masks>
Writes assets/textures/vinyls/atlas.png (one brightness per colour: 0 paint, 85 main, 170 second,
255 outline; per motif 192 x 32 side above 192 x 72 top, the lettering below them) and
native/rust/src/leben/vinyls.json (names, groups, prices, place in the atlas). New motifs in the
list need no change in the code. Ids stay as they are: they are stored in the players' cars.
"""
import json
import pathlib
import sys

from PIL import Image

GAME = pathlib.Path(__file__).resolve().parents[2]
WIDE, SIDE, TOP = 192, 32, 72
COLUMNS = 8
LEVELS = {(0, 0, 0): 0, (255, 0, 0): 85, (0, 255, 0): 170, (0, 0, 255): 255}
# A motif that covers more than this share of the side fits best below the others.
COVERS = 0.45


def mask(path):
    im = Image.open(path).convert("RGB")
    out = Image.new("L", im.size)
    raw = im.tobytes()
    out.putdata([LEVELS[tuple(raw[i : i + 3])] for i in range(0, len(raw), 3)])
    return out


def colours(entry, count):
    return [entry[k] for k in ("farbe_haupt", "farbe_zweit", "farbe_dunkel") if entry.get(k)][:count]


def names(entry):
    return {"name_de": entry["name_de"], "name_en": entry["name_en"]}


class Letters:
    """The small masks in rows below the motifs."""

    def __init__(self, atlas, y):
        self.atlas, self.x, self.y = atlas, 0, y

    def add(self, path):
        im = mask(path)
        if self.x + im.width > self.atlas.width:
            self.x, self.y = 0, self.y + 30
        self.atlas.paste(im, (self.x, self.y))
        rect = [self.x, self.y, im.width, im.height]
        self.x += im.width + 1
        return rect


def main(folder):
    src = pathlib.Path(folder)
    data = json.loads((src / "liste.json").read_text())
    vinyls = data["vinyls"]
    rows = -(-len(vinyls) // COLUMNS)
    atlas = Image.new("L", (WIDE * COLUMNS, rows * (SIDE + TOP) + 90))
    letters = Letters(atlas, rows * (SIDE + TOP))
    motifs, digits = [], [None] * 10
    for i, v in enumerate(vinyls):
        x, y = i % COLUMNS * WIDE, i // COLUMNS * (SIDE + TOP)
        out = {"id": v["id"], **names(v), "gruppe": v["gruppe"], "preis": v["preis"]}
        out |= {"farben": colours(v, v["farben"]), "feld": i}
        if v["seite"]:
            side = mask(src / v["seite"])
            atlas.paste(side, (x, y))
            out["deckt"] = side.histogram()[0] < (1 - COVERS) * WIDE * SIDE
        if v["oben"]:
            atlas.paste(mask(src / v["oben"]), (x, y + SIDE))
        else:
            out["oben"] = False
        if v.get("schrift"):
            out["schrift"] = letters.add(src / v["schrift"])
            out["schrift_an"] = [v["schrift_x"], v["schrift_y"]]
        motifs.append(out)
    for z in data["zeichen"]:
        rect = letters.add(src / z["datei"])
        if z["art"] == "ziffer":
            digits[int(z["zeichen"])] = rect
            continue
        out = {"id": z["id"], "name_de": z["zeichen"], "name_en": z["zeichen"], "gruppe": "schrift"}
        out |= {"preis": z["preis"], "farben": ["#f4f7ff", "#10131f", "#10131f"][: z["farben"]]}
        motifs.append(out | {"schrift": rect})
    assert None not in digits, "a digit is missing"
    groups = [{"id": g["id"], **names(g)} for g in data["gruppen"]]
    out = {"breite": WIDE, "seite": SIDE, "oben": TOP, "spalten": COLUMNS, "gruppen": groups}
    out |= {"ziffern": digits, "motive": motifs}
    folder = GAME / "assets/textures/vinyls"
    folder.mkdir(parents=True, exist_ok=True)
    atlas.save(folder / "atlas.png", optimize=True)
    parts = []
    for key, value in out.items():
        rows = isinstance(value, list) and isinstance(value[0], dict)
        lines = [json.dumps(v, ensure_ascii=False) for v in value] if rows else []
        text = "[\n  " + ",\n  ".join(lines) + "\n ]" if rows else json.dumps(value)
        parts.append(f' "{key}": {text}')
    (GAME / "native/rust/src/leben/vinyls.json").write_text("{\n" + ",\n".join(parts) + "\n}\n")
    print(f"{len(motifs)} Motive, Atlas {atlas.size}")


if __name__ == "__main__":
    main(sys.argv[1])
