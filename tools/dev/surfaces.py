#!/usr/bin/env python3
"""Seamless surfaces of walls, floors and ceilings, used by labels.py.

Their only source is the folder blender-pipeline/bpipe/daten/flaechen: colour, relief and a list with
size and roughness. The game gets just the surfaces that a model uses. One UV unit is one tile.
"""

import json
import shutil
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
PREFIXES = ("vx_flaeche_", "vx_kachel_")
TEXTURES = REPO / "assets/textures/surfaces"
MATERIALS = REPO / "assets/materials/surfaces"
MATERIAL = "res://assets/materials/surfaces/%s.tres"
FILES = ("%s_albedo.webp", "%s_normal.png")
MATERIAL_TEXT = """[gd_resource type="StandardMaterial3D" load_steps=3 format=3]

[ext_resource type="Texture2D" path="res://assets/textures/surfaces/{0}_albedo.webp" id="1"]
[ext_resource type="Texture2D" path="res://assets/textures/surfaces/{0}_normal.png" id="2"]

[resource]
resource_name = "vx_flaeche_{0}"
albedo_texture = ExtResource("1")
roughness = {1}
normal_enabled = true
normal_texture = ExtResource("2")
texture_filter = 5
"""
# Thin walls and floors of the arena are seen from both sides.
BOTH_SIDES = ("arena_",)
BOTH_SIDES_TEXT = "cull_mode = 2\n"
# Plaster whose relief is too coarse for a wall one stands in front of: smaller tiles, flatter.
FINE = ("laden_wand_putz",)
FINE_TEXT = "normal_scale = 0.5\nuv1_scale = Vector3(2, 2, 2)\n"
# Godot adds what is missing here at its next import.
IMPORT_TEXT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality={0}
compress/normal_map={1}
mipmaps/generate=true
detect_3d/compress_to=0
"""


def surface(material: str) -> str | None:
    """The surface a GLB material asks for, None if it is no surface."""
    return next((material.removeprefix(p) for p in PREFIXES if material.startswith(p)), None)


def installed(name: str) -> bool:
    files = [TEXTURES / (f % name) for f in FILES] + [MATERIALS / (name + ".tres")]
    return all(f.is_file() for f in files)


def sync(used: set[str], source: Path, write: bool) -> list[str]:
    """Brings the [used] surfaces up to date with [source]; returns the problems."""
    if not used:
        return []
    known = json.loads((source / "liste.json").read_text(encoding="utf-8"))
    problems = []
    for name in sorted(used):
        if name not in known:
            problems.append("surface %s is not in %s" % (name, source))
        elif write:
            _install(name, known[name], source)
        elif not installed(name) or any(_differs(f % name, source) for f in FILES):
            problems.append("surface %s differs from the source" % name)
    return problems


def _differs(file: str, source: Path) -> bool:
    return (TEXTURES / file).read_bytes() != (source / file).read_bytes()


def _install(name: str, entry: dict, source: Path) -> None:
    TEXTURES.mkdir(parents=True, exist_ok=True)
    MATERIALS.mkdir(parents=True, exist_ok=True)
    for i, pattern in enumerate(FILES):
        file = pattern % name
        shutil.copyfile(source / file, TEXTURES / file)
        settings = TEXTURES / (file + ".import")
        if not settings.is_file():
            relief = i == 1
            text = IMPORT_TEXT.format("false" if relief else "true", 1 if relief else 0)
            settings.write_text(text, encoding="utf-8")
    text = MATERIAL_TEXT.format(name, entry["rauheit"])
    if name.startswith(BOTH_SIDES):
        text += BOTH_SIDES_TEXT
    if name in FINE:
        text += FINE_TEXT
    (MATERIALS / (name + ".tres")).write_text(text, encoding="utf-8")
