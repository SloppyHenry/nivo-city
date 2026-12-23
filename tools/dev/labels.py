#!/usr/bin/env python3
"""Printed labels of bottles, cans and cartons, and the pictures in frames.

Labels: one atlas, one material for all models.

The GLBs carry the UVs and an empty material called "vx_etiketten"; the picture is not in them.
This tool points that material of every GLB at assets/materials/labels.tres (in its .import file)
and copies the atlas from the Blender side, where bottles, cans and the atlas have their only
source (blender-pipeline/bpipe/behaelter.py).

python3 tools/dev/labels.py [--blender <folder>]          write (run Godot's import afterwards)
python3 tools/dev/labels.py --check [--blender <folder>]  exit 1 if a model or the atlas is off

Frames carry an empty material "vx_bild_<motif>" (blender-pipeline/bpipe/bild.py); it is pointed at
assets/materials/pictures/<motif>.tres, which shows assets/textures/bilder/<motif>.png.

A new GLB needs one Godot import first, so that its .import file exists.
"""

import argparse
import json
import re
import shutil
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
MATERIAL = "vx_etiketten"
SHARED = "res://assets/materials/labels.tres"
ATLAS = REPO / "assets" / "textures" / "labels" / "atlas.png"
SOURCE = Path("blender-pipeline/bpipe/daten/etiketten/atlas.png")
PICTURE = "vx_bild_"
PICTURES = "res://assets/materials/pictures/%s.tres"
PICTURE_MATERIAL = """[gd_resource type="StandardMaterial3D" load_steps=2 format=3]

[ext_resource type="Texture2D" path="res://assets/textures/bilder/%s.png" id="1"]

[resource]
resource_name = "vx_bild_%s"
albedo_texture = ExtResource("1")
roughness = 0.75
emission_enabled = true
emission_energy_multiplier = 0.12
emission_texture = ExtResource("1")
texture_filter = 5
"""
BLOCK = re.compile(r"^_subresources=(\{.*?\})$(?=\n\w+/|\n*\Z)", re.M | re.S)


def shared(name: str) -> str | None:
    """The shared material for the GLB material [name], None if it keeps its own."""
    if name == MATERIAL:
        return SHARED
    return PICTURES % name.removeprefix(PICTURE) if name.startswith(PICTURE) else None


def printed(glb: Path) -> list[str]:
    """Materials of the GLB that get a shared one (reads only its JSON part)."""
    with glb.open("rb") as f:
        head = f.read(20)
        if head[:4] != b"glTF":
            return []
        data = json.loads(f.read(struct.unpack("<I", head[12:16])[0]))
    names = {m.get("name", "") for m in data.get("materials", [])}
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
    if not (REPO / "assets/textures/bilder" / (motif + ".png")).is_file():
        return "no picture assets/textures/bilder/%s.png" % motif
    file = REPO / "assets/materials/pictures" / (motif + ".tres")
    if file.is_file():
        return None
    if not write:
        return "material pictures/%s.tres missing" % motif
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(PICTURE_MATERIAL % (motif, motif), encoding="utf-8")
    return None


def link(glb: Path, names: list[str], write: bool) -> str | None:
    """Links one model; returns the problem, None if it is fine."""
    for name in names:
        problem = picture_material(name, write) if name.startswith(PICTURE) else None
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
        source = args.blender / SOURCE
        if not ATLAS.is_file() or ATLAS.read_bytes() != source.read_bytes():
            if args.check:
                problems.append("atlas differs from the source")
            else:
                shutil.copyfile(source, ATLAS)
                print("atlas copied")
    models = {g: printed(g) for g in sorted((REPO / "assets" / "models").rglob("*.glb"))}
    models = {g: names for g, names in models.items() if names}
    for glb, names in models.items():
        problem = link(glb, names, not args.check)
        if problem:
            problems.append(f"{glb.relative_to(REPO)}: {problem}")
    print("\n".join(problems) if problems else f"all {len(models)} models with labels or pictures ok")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
