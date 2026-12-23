#!/usr/bin/env python3
"""Printed labels of bottles, cans and cartons: one atlas, one material for all models.

The GLBs carry the UVs and an empty material called "vx_etiketten"; the picture is not in them.
This tool points that material of every GLB at assets/materials/labels.tres (in its .import file)
and copies the atlas from the Blender side, where bottles, cans and the atlas have their only
source (blender-pipeline/bpipe/behaelter.py).

python3 tools/dev/labels.py [--blender <folder>]          write (run Godot's import afterwards)
python3 tools/dev/labels.py --check [--blender <folder>]  exit 1 if a model or the atlas is off

A new GLB needs one Godot import first, so that its .import file exists.
"""

import argparse
import json
import shutil
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
MATERIAL = "vx_etiketten"
SHARED = "res://assets/materials/labels.tres"
ATLAS = REPO / "assets" / "textures" / "labels" / "atlas.png"
SOURCE = Path("blender-pipeline/bpipe/daten/etiketten/atlas.png")
EMPTY = "_subresources={}"
LINKED = (
    '_subresources={\n"materials": {\n"%s": {\n"use_external/enabled": true,\n'
    '"use_external/path": "%s"\n}\n}\n}' % (MATERIAL, SHARED)
)


def has_label(glb: Path) -> bool:
    """Whether the GLB has the label material (reads only its JSON part)."""
    with glb.open("rb") as f:
        head = f.read(20)
        if head[:4] != b"glTF":
            return False
        data = json.loads(f.read(struct.unpack("<I", head[12:16])[0]))
    return any(m.get("name") == MATERIAL for m in data.get("materials", []))


def link(glb: Path, write: bool) -> str | None:
    """Links one model; returns the problem, None if it is fine."""
    file = glb.with_name(glb.name + ".import")
    if not file.is_file():
        return "no .import yet, run the Godot import first"
    text = file.read_text(encoding="utf-8")
    if SHARED in text:
        return None
    if EMPTY not in text:
        return "has other import settings, link the material by hand"
    if not write:
        return "label material not linked"
    file.write_text(text.replace(EMPTY, LINKED), encoding="utf-8")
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
    models = [g for g in sorted((REPO / "assets" / "models").rglob("*.glb")) if has_label(g)]
    for glb in models:
        problem = link(glb, not args.check)
        if problem:
            problems.append(f"{glb.relative_to(REPO)}: {problem}")
    print("\n".join(problems) if problems else f"all {len(models)} models with labels ok")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
