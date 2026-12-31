#!/usr/bin/env python3
"""Printed labels of bottles, cans and cartons, books, and the pictures in frames.

Labels, books and shop goods: one atlas and one material each for all models.

The GLBs carry the UVs and an empty material ("vx_etiketten", "vx_buecher", "vx_waren", "vx_kleinkram"); the
picture is not in them. This tool points that material of every GLB at assets/materials/labels.tres, books.tres,
goods.tres or small_goods.tres (in its .import file) and copies the atlases from the Blender side, where bottles, cans, books and both
atlases have their only source (blender-pipeline/bpipe/behaelter.py and buch.py).

python3 tools/dev/labels.py [--blender <folder>]          write (run Godot's import afterwards)
python3 tools/dev/labels.py --check [--blender <folder>]  exit 1 if a model or the atlas is off

Frames carry an empty material "vx_bild_<motif>" (blender-pipeline/bpipe/bild.py); it is pointed at
assets/materials/pictures/<motif>.tres, which shows assets/textures/bilder/<motif>.webp or .png. Neon signs,
displays and stained glass shine on their own (GLOW).

Walls, floors and ceilings carry an empty material "vx_flaeche_<name>"; surfaces.py links it and copies
the pictures of the surfaces that models use from the Blender side.

A new GLB needs one Godot import first, so that its .import file exists.
"""

import argparse
import json
import re
import shutil
import struct
import sys
from pathlib import Path

import surfaces

REPO = Path(__file__).resolve().parent.parent.parent
DATA = Path("blender-pipeline/bpipe/daten")
SHARED = {
    "vx_etiketten": "res://assets/materials/labels.tres",
    "vx_buecher": "res://assets/materials/books.tres",
    "vx_waren": "res://assets/materials/goods.tres",
    "vx_kleinkram": "res://assets/materials/small_goods.tres",
}
ATLASES = {
    REPO / "assets/textures/labels/atlas.png": DATA / "etiketten/atlas.png",
    REPO / "assets/textures/books/atlas.png": DATA / "buecher/atlas.png",
    REPO / "assets/textures/goods/atlas.png": DATA / "waren/atlas.png",
    REPO / "assets/textures/small_goods/atlas.png": DATA / "kleinkram/atlas.png",
}
PICTURE = "vx_bild_"
# The game itself puts the pictures of the evening on the LED walls (src/world/arena/band_wall.gd).
OWN_PICTURES = {"arena"}
PICTURES = "res://assets/materials/pictures/%s.tres"
PICTURE_MATERIAL = """[gd_resource type="StandardMaterial3D" load_steps=2 format=3]

[ext_resource type="Texture2D" path="res://assets/textures/bilder/%s" id="1"]

[resource]
resource_name = "vx_bild_%s"
albedo_texture = ExtResource("1")
roughness = 0.75
emission_enabled = true
emission_energy_multiplier = %s
emission_texture = ExtResource("1")
texture_filter = 5
"""
# Pictures of things without power or under dust: no light of their own.
DULL = "ruine_"
CUT_OUT = "transparency = 1\ncull_mode = 2\n"
GLOW = {
    "neon_": 2.2,
    "wartenummer": 0.9,
    "quoten_": 0.9,
    "glas_": 0.7,
    "schirm_": 0.9,
    "slot_": 0.45,
    "musikbox_": 0.8,
    "flipper_kopf": 0.8,
}
GLOW |= {"sternwarte_himmel": 1.1, "sternwarte_ziel_": 0.9}
GLOW |= {"fg_leuchten": 2.2, "fg_mond": 1.6, "fg_schirm_": 0.9, "leinwand_": 1.1, "kino_": 0.9, "flug_": 0.9, "radarbild": 0.9, "kw_anzeige_": 0.9, "kw_schirm_": 0.9, "kw_tafel_": 0.9, "film_": 0.35}
BLOCK = re.compile(r"^_subresources=(\{.*?\})$(?=\n\w+/|\n*\Z)", re.M | re.S)


def shared(name: str) -> str | None:
    """The shared material for the GLB material [name], None if it keeps its own."""
    if name in SHARED:
        return SHARED[name]
    if surfaces.surface(name):
        return surfaces.path(name)
    return PICTURES % name.removeprefix(PICTURE) if name.startswith(PICTURE) else None


def printed(glb: Path) -> list[str]:
    """Materials of the GLB that get a shared one (reads only its JSON part)."""
    with glb.open("rb") as f:
        head = f.read(20)
        if head[:4] != b"glTF":
            return []
        data = json.loads(f.read(struct.unpack("<I", head[12:16])[0]))
    names = {m.get("name", "") for m in data.get("materials", [])}
    if glb.parent.name in OWN_PICTURES:
        names = {n for n in names if not n.startswith(PICTURE)}
    return sorted(n for n in names if shared(n))


def block(names: list[str]) -> str:
    """The import entry that links [names], written the way Godot does."""
    row = '"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n'
    row += '"use_external/path": "%s"\n}'
    rows = [row % (n, shared(n), shared(n)) for n in names]
    return '{\n"materials": {\n%s\n}\n}' % ",\n".join(rows)


def picture_material(name: str, write: bool) -> str | None:
    """Creates the shared material of a frame's picture; returns the problem."""
    motif = name.removeprefix(PICTURE)
    files = [motif + end for end in (".webp", ".png")]
    picture = next((f for f in files if (REPO / "assets/textures/bilder" / f).is_file()), None)
    if not picture:
        return "no picture assets/textures/bilder/%s" % files[0]
    file = REPO / "assets/materials/pictures" / (motif + ".tres")
    if file.is_file():
        return None
    if not write:
        return "material pictures/%s.tres missing" % motif
    file.parent.mkdir(parents=True, exist_ok=True)
    glow = next((v for k, v in GLOW.items() if motif.startswith(k)), 0.12)
    text = PICTURE_MATERIAL % (picture, motif, glow)
    if motif.startswith(DULL):
        text = "".join(row for row in text.splitlines(True) if not row.startswith("emission_"))
    if motif.startswith("neon_"):
        text += CUT_OUT
    file.write_text(text, encoding="utf-8")
    return None


def link(glb: Path, names: list[str], write: bool) -> str | None:
    """Links one model; returns the problem, None if it is fine."""
    for name in names:
        problem = picture_material(name, write) if name.startswith(PICTURE) else None
        if problem:
            return problem
        if surfaces.surface(name) and not surfaces.installed(surfaces.surface(name)):
            return "surface %s is not in the game, run with --blender" % surfaces.surface(name)
        problem = surfaces.tinted_material(name, write)
        if problem:
            return problem
    file = glb.with_name(glb.name + ".import")
    if not file.is_file():
        return "no .import yet, run the Godot import first"
    text = file.read_text(encoding="utf-8")
    found = BLOCK.search(text)
    if found and found[1] == block(names):
        return None
    own = found and all(shared(n) for n in re.findall(r'^"([^"/]+)": \{', found[1], re.M)[1:])
    if not own:
        return "has other import settings, link the material by hand"
    if not write:
        return "material not linked"
    file.write_text(text[: found.start(1)] + block(names) + text[found.end(1) :], encoding="utf-8")
    print("linked:", glb.relative_to(REPO))
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--blender", type=Path)
    args = parser.parse_args()
    problems = []
    if args.blender:
        for atlas, source in ATLASES.items():
            source = args.blender / source
            if atlas.is_file() and atlas.read_bytes() == source.read_bytes():
                continue
            if args.check:
                problems.append("%s differs from the source" % atlas.relative_to(REPO))
            else:
                atlas.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(source, atlas)
                print("copied:", atlas.relative_to(REPO))
    models = {g: printed(g) for g in sorted((REPO / "assets" / "models").rglob("*.glb"))}
    models = {g: names for g, names in models.items() if names}
    if args.blender:
        used = {surfaces.surface(n) for names in models.values() for n in names} - {None}
        problems += surfaces.sync(used, args.blender / DATA / "flaechen", not args.check)
    for glb, names in models.items():
        problem = link(glb, names, not args.check)
        if problem:
            problems.append(f"{glb.relative_to(REPO)}: {problem}")
    print("\n".join(problems) if problems else f"all {len(models)} models with labels, books, pictures or surfaces ok")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
