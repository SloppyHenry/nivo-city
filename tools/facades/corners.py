#!/usr/bin/env python3
"""Finds the corner pilasters of the houses and writes where their quoins sit.

A pilaster is a strip of one material, 0.4–0.9 m wide on both faces of an outer corner. Each gets
stones of 0.5 m, long and short in turn; `src/world/assets/corner_stones.gd` builds them.
Run again after `assign.py` whenever a building GLB changes (the table holds the file sizes, a test compares them):
    uv run --no-project --with numpy python tools/facades/corners.py
"""

import json
import re
from collections import Counter, defaultdict
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from assign import CHURCH, MONUMENT, NO_HOUSE, OUT, SKIP, SLUM, STYLES, TOWER, WORKS
from assign import column, local, read

TABLE = OUT.parent / "corners.json"
CELL = 0.125  # sampling of the walls (m)
STONE = 4  # cells per stone
WIDE = (3, 7)  # cells of a pilaster face
LOW = 5  # stones a corner needs
REACH = 0.33  # longest stone (m)
# Glass towers, works and huts have no ashlar corners, landmarks have corners of their own.
PLAIN_STYLES = [id(s) for s in (TOWER, WORKS, SLUM, CHURCH, MONUMENT)]
# Neither have timber houses, halls and modern buildings.
NO_QUOINS = re.compile(
    r"altstadt/haus_fachwerk|arbeit/rechenzentrum|fahrzeughandel/|freizeit/(autokino|xxl_kino)"
    r"|haeuser/(.*holz.*|bungalow_modern|flachbau_neon|vorstadt_garage)|laeden/moebelhaus"
    r"|stadtbauten/(halle_|lagerhalle|parkhaus|supermarkt|tankstelle)|villen/villa_(lodge|modern)"
)
# Pilasters of these tiles only.
MASONRY = {"putz_glatt", "rauputz", "putz_alt", "sandsteinquader", "tuffstein", "granitsockel"}


def triangles(path: Path):
    """[(material, is wall paint, triangles)] of the near stage, None without the model."""
    got = read(path)
    if got is None:
        return None
    j, blob = got
    out = []

    def walk(i, above):
        n = j["nodes"][i]
        if n.get("name", "").endswith(SKIP):
            return
        m = above @ local(n)
        for q in j["meshes"][n["mesh"]]["primitives"] if "mesh" in n else []:
            mat = j["materials"][q["material"]] if "material" in q else {}
            name = mat.get("name", "")
            p = column(j, blob, q["attributes"]["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
            t = p[column(j, blob, q["indices"]).ravel().reshape(-1, 3)] if "indices" in q else None
            paint = bool(re.fullmatch(r"vx_[0-9a-f]{6}", name))
            paint &= max(mat.get("emissiveFactor", [0])) == 0
            out.append((name, paint, p.reshape(-1, 3, 3) if t is None else t))
        for c in n.get("children", []):
            walk(c, m)

    for i in j["scenes"][j.get("scene", 0)]["nodes"]:
        walk(i, np.eye(4))
    return out


def faces(parts):
    """(axis, side, plane) -> {(row, cell): material} for the upright faces along the axes."""
    out = defaultdict(dict)
    for name, paint, t in parts:
        if not paint or not len(t):
            continue
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
        for axis in (0, 2):
            s = t[np.abs(n[:, axis]) > 0.98]
            side = np.sign(n[np.abs(n[:, axis]) > 0.98][:, axis]).astype(int)
            uv = s[:, :, [2 - axis, 1]] / CELL - 0.5
            lo, hi = np.ceil(uv.min(1) - 1e-6).astype(int), np.floor(uv.max(1) + 1e-6).astype(int)
            for k in np.nonzero((hi >= lo).all(1))[0]:
                a, b, c = uv[k]
                gu, gy = np.meshgrid(np.arange(lo[k][0], hi[k][0] + 1), np.arange(lo[k][1], hi[k][1] + 1))
                e = [
                    (q[0] - p[0]) * (gy - p[1]) - (q[1] - p[1]) * (gu - p[0])
                    for p, q in ((a, b), (b, c), (c, a))
                ]
                e = np.stack(e)
                ins = (e >= -1e-6).all(0) | (e <= 1e-6).all(0)
                plane = out[axis, int(side[k]), round(float(s[k, 0, axis]), 2)]
                for u, y in zip(gu[ins].tolist(), gy[ins].tolist()):
                    plane[y, u] = name
    return out


def strips(plane: dict):
    """Runs of one material in each row: (row, first cell, last cell, material)."""
    last = None
    for (y, u), m in sorted(plane.items()):
        if last and last[0] == y and last[2] == u - 1 and last[3] == m:
            last[2] = u
            continue
        if last:
            yield last
        last = [y, u, u, m]
    if last:
        yield last


def find(path: Path, masonry: set) -> list:
    """Corners [x, z, side x, side z, foot, reach x, reach z, stones]; a stone is its material or ""."""
    parts = triangles(path)
    if not parts or not any(len(t) for _, _, t in parts):
        return []
    half = defaultdict(dict)  # (axis) -> corner -> {row: (material, width, other end)}
    for (axis, side, at), plane in faces(parts).items():
        for y, a, b, m in strips(plane):
            if m not in masonry or not WIDE[0] <= b - a + 1 <= WIDE[1]:
                continue
            for way, end, far in ((-1, a, b + 1), (1, b + 1, a)):
                half[axis].setdefault((side, way, at, end), {})[y] = (m, b - a + 1, far)
    by_edge = defaultdict(list)
    for (side, way, at, end), rows in half[2].items():
        by_edge[way, side, end].append((at, rows))
    boxes = [(t.min(1), t.max(1)) for _, _, t in parts if len(t)]
    lo, hi = np.concatenate([b[0] for b in boxes]), np.concatenate([b[1] for b in boxes])
    out = []
    for (sx, sz, x, end), rows in half[0].items():
        for z, others in by_edge[sx, sz, round(x / CELL)]:
            if abs(z / CELL - end) > 0.6:
                continue
            same = {
                y: r[0]
                for y, r in rows.items()
                if y in others and others[y][0] == r[0] and not post(half, r, others[y], sx, sz, x, z, y)
            }
            if len(same) < LOW * STONE:
                continue
            best = max(range(STONE), key=lambda p: len(cells(same, p)))
            got = cells(same, best)
            if len(got) < LOW:
                continue
            first, last = min(got), max(got)
            foot = (first * STONE + best) * CELL
            wide = min(min(rows[y][1], others[y][1]) for y in same) * CELL
            reach = [min(REACH, wide - 0.1)] * 2
            stones = [got.get(k, "") for k in range(first, last + 1)]
            for axis, at, side, edge, way in ((0, x, sx, z, sz), (2, z, sz, x, sx)):
                u = 2 - axis
                front = lo[:, axis] * side if side > 0 else -hi[:, axis]
                back = hi[:, axis] if side > 0 else -lo[:, axis]
                gap = edge - hi[:, u] if way > 0 else lo[:, u] - edge
                deep = edge - lo[:, u] if way > 0 else hi[:, u] - edge
                on = (back > side * at + 0.02) & (front < side * at + 0.06) & (deep > 0.0) & (gap < REACH)
                on &= (hi[:, 1] > foot) & (lo[:, 1] < foot + len(stones) * 0.5)
                beside = {}  # stone -> gap to something upright next to it, a neon tube
                for g, y0, y1 in zip(gap[on], lo[on][:, 1], hi[on][:, 1]):
                    a, b = int((y0 - foot + 0.02) // 0.5), int((y1 - foot - 0.02) // 0.5)
                    for k in range(max(a, 0), min(b, len(stones) - 1) + 1):
                        if g > 0.2:
                            beside[k] = min(beside.get(k, REACH), g)
                        else:
                            stones[k] = ""
                if len(beside) > len(stones) / 2:
                    reach[u // 2] = min(reach[u // 2], min(beside.values()) - 0.02)
            if sum(map(bool, stones)) >= LOW:
                out.append([x, z, sx, sz, foot, *(round(r, 2) for r in reach), stones])
    return [c for c in out if any(facing(c, o) for o in out)]


def facing(c: list, o: list) -> bool:
    """Corners of a house come in pairs across a wall; bays and pillars on a front do not."""
    x, z = abs(c[0] - o[0]), abs(c[1] - o[1])
    return (z < 0.3 and x > 3 and c[2] == -o[2]) or (x < 0.3 and z > 3 and c[3] == -o[3])


def post(half, r, o, sx, sz, x, z, y) -> bool:
    """Free posts and chimneys: the strip ends in another corner."""
    a = half[2].get((-sz, sx, round(r[2] * CELL, 2), round(x / CELL)), {})
    b = half[0].get((-sx, sz, round(o[2] * CELL, 2), round(z / CELL)), {})
    return y in a or y in b


def cells(rows: dict, phase: int) -> dict:
    """Stone number -> material where all rows of a stone are there in one material."""
    out = {}
    for k in {(y - phase) // STONE for y in rows}:
        got = {rows.get(k * STONE + phase + i) for i in range(STONE)}
        if len(got) == 1 and None not in got:
            out[k] = got.pop()
    return out


def entry(path: Path):
    key = f"{path.parent.name}/{path.stem}"
    tiles = json.loads(OUT.read_text()).get(key, {})
    corners = find(path, {m for m, pair in tiles.items() if pair[0] in MASONRY})
    mats = sorted({m for c in corners for m in c[7] if m})
    for c in corners:
        c[7] = "".join(str(mats.index(m)) if m else "." for m in c[7])
    return key, {"size": path.stat().st_size, "materials": mats, "corners": corners}


def main() -> None:
    paths = [
        p
        for p in sorted(Path("assets/models").glob("*/*.glb"))
        if p.parent.name in STYLES
        and id(STYLES[p.parent.name]) not in PLAIN_STYLES
        and not NO_HOUSE.match(f"{p.parent.name}/{p.stem}")
        and not NO_QUOINS.match(f"{p.parent.name}/{p.stem}")
    ]
    with Pool(6) as pool:
        table = {k: v for k, v in pool.imap(entry, paths) if v["corners"] and len(v["materials"]) < 10}
    TABLE.write_text("{\n" + ",\n".join(f"{json.dumps(k)}: {json.dumps(v)}" for k, v in table.items()) + "\n}\n")
    stones = {k: sum(len(c[7]) - c[7].count(".") for c in v["corners"]) for k, v in table.items()}
    print(len(paths), "models,", len(table), "with quoins,", sum(stones.values()), "stones")
    print(dict(Counter(k.split("/")[0] for k in table)))
    print("most:", sorted(stones.items(), key=lambda s: -s[1])[:12])


if __name__ == "__main__":
    main()
