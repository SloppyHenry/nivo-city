"""Solid parts of models one walks on (party ship and its pier): everything between knee and
chest above each deck becomes thick lines [x1, z1, x2, z2, half, y, top] in model space (Godot axes).

  uv run --with numpy python tools/dev/haus/deck_solids.py [picture-dir]   (pictures: --with pillow)

Writes resources/world/deck_solids.json ([PartyShip]).
"""

import json
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
MODELS = ROOT / "assets/models/partyschiff"
OUT = ROOT / "resources/world/deck_solids.json"
CELL = 0.125
# Above the deck (m) that counts, and the smallest area (m²) of a thing: stools stay soft.
BAND = (0.45, 1.15)
SMALL = 0.3
# Model: decks as height and the area (x0, z0, x1, z1) looked at.
DECKS = {
    "partyschiff": [(1.75, (-4.0, -15.2, 4.0, 15.2)), (5.0, (-4.0, -8.0, 4.0, 12.0))],
    "anleger": [(0.75, (-9.6, -14.6, 9.6, 0.2))],
}
# Stairs between the decks (x0, z0, x1, z1), walked on as a slope.
STAIRS = {("partyschiff", 1.75): (-3.3, 8.3, -1.95, 13.5)}
SKIP = ("_fern", "_tor_r", "_schraube")


def triangles(path):
    data = path.read_bytes()
    n = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20 : 20 + n]), data[28 + n :]

    def read(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        size = np.dtype(kind).itemsize * width
        step = v.get("byteStride", size)
        raw = np.frombuffer(blob, np.uint8, step * (a["count"] - 1) + size, at)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], size), (step, 1))
        return np.frombuffer(rows.tobytes(), kind).reshape(-1, width)

    for node in doc["nodes"]:
        if "mesh" not in node or node["name"].endswith(SKIP):
            continue
        move = np.array(node.get("translation", [0, 0, 0]))
        for p in doc["meshes"][node["mesh"]]["primitives"]:
            yield (read(p["attributes"]["POSITION"]) + move)[read(p["indices"]).ravel()].reshape(-1, 3, 3)


def raster(tris, deck, area):
    x0, z0, x1, z1 = area
    grid = np.zeros((int((z1 - z0) / CELL), int((x1 - x0) / CELL)), bool)
    lo, hi = deck + BAND[0], deck + BAND[1]
    near = (tris[:, :, 1].max(1) > lo) & (tris[:, :, 1].min(1) < hi)
    for t in tris[near]:
        size = max(np.linalg.norm(t[1] - t[0]), np.linalg.norm(t[2] - t[0]), np.linalg.norm(t[2] - t[1]))
        k = int(size / (CELL * 0.5)) + 2
        a, b = np.meshgrid(np.linspace(0, 1, k), np.linspace(0, 1, k))
        ok = a + b <= 1.0
        p = t[0] + a[ok][:, None] * (t[1] - t[0]) + b[ok][:, None] * (t[2] - t[0])
        p = p[(p[:, 1] > lo) & (p[:, 1] < hi)]
        i = ((p[:, 2] - z0) / CELL).astype(int)
        j = ((p[:, 0] - x0) / CELL).astype(int)
        ok = (i >= 0) & (j >= 0) & (i < grid.shape[0]) & (j < grid.shape[1])
        grid[i[ok], j[ok]] = True
    return grid


def drop_small(grid):
    seen = np.zeros_like(grid)
    for start in zip(*np.nonzero(grid)):
        if seen[start]:
            continue
        seen[start] = True
        part, todo = [], [start]
        while todo:
            i, j = todo.pop()
            part.append((i, j))
            for u in range(max(i - 1, 0), min(i + 2, grid.shape[0])):
                for v in range(max(j - 1, 0), min(j + 2, grid.shape[1])):
                    if grid[u, v] and not seen[u, v]:
                        seen[u, v] = True
                        todo.append((u, v))
        cells = np.array(part)
        if np.prod((np.ptp(cells, 0) + 1) * CELL) < SMALL:
            grid[tuple(cells.T)] = False


def lines(grid, deck, area):
    """Greedy cover with rectangles, each as its middle line and half its thickness."""
    left, out = grid.copy(), []
    while left.any():
        best = (0, None)
        for i, j in zip(*np.nonzero(left)):
            if (i and left[i - 1, j]) and (j and left[i, j - 1]):
                continue
            wide, deep = left.shape[1], 0
            while i + deep < left.shape[0] and left[i + deep, j]:
                run = np.argmin(np.append(left[i + deep, j : j + wide], False))
                wide, deep = min(wide, int(run)), deep + 1
                best = max(best, (wide * deep, (i, j, deep, wide)), key=lambda e: e[0])
        i, j, deep, wide = best[1]
        left[i : i + deep, j : j + wide] = False
        x, z = area[0] + j * CELL, area[1] + i * CELL
        w, d = wide * CELL, deep * CELL
        half = min(w, d) / 2
        ends = (x + half, z + d / 2, x + w - half, z + d / 2) if w >= d else (x + w / 2, z + half, x + w / 2, z + d - half)
        out.append([round(v, 3) for v in (*ends, half, deck, BAND[1])])
    return out


def main():
    result = {}
    for name, decks in DECKS.items():
        tris = np.concatenate(list(triangles(MODELS / f"{name}.glb")))
        result[name] = []
        for deck, area in decks:
            grid = raster(tris, deck, area)
            if (name, deck) in STAIRS:
                a, b, c, d = STAIRS[name, deck]
                rows = slice(int((b - area[1]) / CELL), int((d - area[1]) / CELL))
                grid[rows, int((a - area[0]) / CELL) : int((c - area[0]) / CELL)] = False
            drop_small(grid)
            result[name] += lines(grid, deck, area)
            if len(sys.argv) > 1:
                from PIL import Image

                img = Image.fromarray((~grid * 255).astype(np.uint8))
                img.resize((img.width * 5, img.height * 5), 0).save(f"{sys.argv[1]}/{name}_{deck}.png")
        print(name, len(result[name]), "lines")
    OUT.write_text(json.dumps(result, separators=(",", ":")) + "\n")


main()
