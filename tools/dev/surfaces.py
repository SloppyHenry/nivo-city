#!/usr/bin/env python3
"""Seamless surfaces of walls, floors and ceilings, used by labels.py.

Their only source is the folder blender-pipeline/bpipe/daten/flaechen: colour, relief and a list with
size and roughness. The game gets just the surfaces that a model uses. One UV unit is one tile.

Furniture uses grey tiles in its own colours: "vx_<colour>__<tile>" becomes a material per colour, whose
colour makes up for the grey of the tile (see src/world/assets/tinted_tile.gd).
"""

import json
import re
import shutil
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
PREFIXES = ("vx_flaeche_", "vx_kachel_")
TEXTURES = REPO / "assets/textures/surfaces"
MATERIALS = REPO / "assets/materials/surfaces"
MATERIAL = "res://assets/materials/surfaces/%s.tres"
TINTED = re.compile(r"vx_([0-9a-f]{6})__(\w+)")
TINTED_MATERIALS = REPO / "assets/materials/furniture"
TINTED_MATERIAL = "res://assets/materials/furniture/%s.tres"
# Brightness of the tiles, as in tinted_tile.gd.
MEAN = (0.8, 0.8, 0.8)
GROUNDS = {"moebel_rost": (0.7216, 0.6902, 0.6039), "moebel_lochblech": (1.0, 1.0, 1.0)}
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
# Plaster whose relief is too coarse from near by: strength of the relief, repeats per tile.
# Lamps graze the ceiling, where even a flat relief looks like waves.
FINE = {"laden_wand_putz": (0.5, 2), "decke_putz": (0.2, 3)}
FINE_TEXT = "normal_scale = {0}\nuv1_scale = Vector3({1}, {1}, {1})\n"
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
    tinted = TINTED.fullmatch(material)
    if tinted:
        return tinted[2]
    return next((material.removeprefix(p) for p in PREFIXES if material.startswith(p)), None)


def path(material: str) -> str:
    """The shared material of the game for the surface [material]."""
    if TINTED.fullmatch(material):
        return TINTED_MATERIAL % material
    return MATERIAL % surface(material)


def tinted_material(material: str, write: bool) -> str | None:
    """Creates the material of a tile in a furniture colour; returns the problem."""
    found = TINTED.fullmatch(material)
    if not found:
        return None
    plain = (MATERIALS / (found[2] + ".tres")).read_text(encoding="utf-8")
    color = [int(found[1][i : i + 2], 16) / 255 for i in (0, 2, 4)]
    ground = GROUNDS.get(found[2], MEAN)
    color = [_to_srgb(_to_linear(c) / _to_linear(g)) for c, g in zip(color, ground)]
    text = plain.replace('resource_name = "vx_flaeche_%s"' % found[2], 'resource_name = "%s"' % material)
    # The models carry the shading of their corners in the vertex colours.
    text = text.replace(
        "albedo_texture =",
        "vertex_color_use_as_albedo = true\nalbedo_color = Color(%.5g, %.5g, %.5g, 1)\nalbedo_texture =" % tuple(color),
    )
    file = TINTED_MATERIALS / (material + ".tres")
    if file.is_file() and file.read_text(encoding="utf-8") == text:
        return None
    if not write:
        return "material furniture/%s.tres missing or outdated" % material
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(text, encoding="utf-8")
    return None


def _to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _to_srgb(c: float) -> float:
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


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
        text += FINE_TEXT.format(*FINE[name])
    (MATERIALS / (name + ".tres")).write_text(text, encoding="utf-8")
