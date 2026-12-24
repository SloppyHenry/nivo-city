#!/usr/bin/env python3
"""Puts the car parks on the default map and levels the terrain below them.

    python3 tools/dev/karten/parkanlagen_setzen.py

Replaces all entries of the group `parken`, so it can run again after somebody else changed
the map or its terrain. No house gives way to any of the sites; check them afterwards with
`parkanlagen_plaetze.gd`.
"""
import array
import base64
import json
import math
import zlib

MAP = "resources/karten/neontal/karte.json"
# model, x, z, rotation in degrees (front to the street); half width and depth of the plot
SITES = [
    ("park_lot_city", 87.19, 638.4, -104.87, 19.0, 12.0),
    ("park_lot_ev_hub", 431.55, -274.02, -90.05, 17.0, 13.0),
    ("park_underground_entry", -109.31, 641.03, -87.89, 26.0, 14.0),
    ("park_garage_multi", 437.6, 744.3, 171.41, 29.25, 14.75),
    ("park_garage_modern_nivo", 777.55, 122.22, -171.66, 29.25, 14.75),
    ("park_truck_yard", 958.0, -221.47, -83.38, 36.0, 23.75),
]
# Level up to this far from the plot (more than the diagonal of a cell), then blended (m).
FULL, FADE = 12.0, 32.0


class Terrain:
    def __init__(self, raw):
        self.raw = raw
        self.ox, self.oz = raw["ursprung"]
        self.cell, self.width, self.depth = raw["zelle"], raw["breite"], raw["tiefe"]
        self.h = array.array("f")
        self.h.frombytes(zlib.decompress(base64.b64decode(raw["hoehe"])))

    def at(self, x, z):
        u, v = (x - self.ox) / self.cell, (z - self.oz) / self.cell
        i, j = int(u), int(v)
        a, b, k = u - i, v - j, j * self.width + i
        h, w = self.h, self.width
        north = h[k] * (1 - a) + h[k + 1] * a
        south = h[k + w] * (1 - a) + h[k + w + 1] * a
        return north * (1 - b) + south * b

    def level(self, x, z, rot, half_x, half_z):
        """Height of the kerb in front of the site, for everything below it."""
        c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
        goal = self.at(x - half_z * s, z - half_z * c)
        most = 0.0
        for j in range(self.depth):
            for i in range(self.width):
                dx, dz = self.ox + i * self.cell - x, self.oz + j * self.cell - z
                if abs(dx) + abs(dz) > 200.0:
                    continue
                side = max(abs(dx * c - dz * s) - half_x, 0.0)
                deep = max(abs(dx * s + dz * c) - half_z, 0.0)
                t = min(max((math.hypot(side, deep) - FULL) / (FADE - FULL), 0.0), 1.0)
                t = t * t * (3 - 2 * t)
                k = j * self.width + i
                new = goal * (1 - t) + self.h[k] * t
                most = max(most, abs(new - self.h[k]))
                self.h[k] = new
        return goal, most

    def pack(self):
        self.raw["hoehe"] = base64.b64encode(zlib.compress(self.h.tobytes(), 6)).decode()


def main():
    with open(MAP, encoding="utf-8") as f:
        data = json.load(f)
    placed = data["gebaeude"]["gesetzt"]
    placed[:] = [e for e in placed if not e["key"].startswith("parken/")]
    terrain = Terrain(data["gelaende"])
    changed = False
    for model, x, z, rot, half_x, half_z in SITES:
        placed.append({"key": "parken/" + model, "x": x, "z": z, "rot": rot})
        goal, most = terrain.level(x, z, rot, half_x, half_z)
        changed = changed or most > 0.001
        print(f"{model}: {goal:.2f} m, terrain moved by up to {most:.2f} m")
    if changed:
        terrain.pack()
    with open(MAP, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent="\t")


if __name__ == "__main__":
    main()
