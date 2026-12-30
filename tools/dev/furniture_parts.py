#!/usr/bin/env python3
"""Read the moving and switched parts of the furniture and the things lying on it.

furniture_parts.py            writes native/rust/src/leben/moebel_teile.json and
                              resources/interiors/moebel_zubehoer.json
furniture_parts.py --check    only compares

Both come from the extras of the GLBs in assets/models/innen/wohnungsmoebel and of the pieces the
catalog shares with other buildings. A control is one thing to press: {"id", "art", "name", "an"
(as the model stands), "ort" (middle, seen from the spot of the piece),
"bewegt": [[part, "dreh", axis, degrees] | [part, "weg", way in m]], "zeigt": [parts],
"versteckt": [parts], "dreht": [[part, axis, seconds per turn]]}. Run it after every new export.
"""

import argparse
import json
import re
import struct
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
MODELS = REPO / "assets/models/innen/wohnungsmoebel"
CATALOG = REPO / "native/rust/src/leben/wohnungsmoebel_katalog.json"
THINGS = REPO / "assets/models/innen/haushalt"
CONTROLS = REPO / "native/rust/src/leben/moebel_teile.json"
GOODS = REPO / "resources/interiors/moebel_zubehoer.json"
# Parts that open, by the start of their name, longest first.
OPENING = {
    "tuer_gefrier": "Gefrierfach",
    "tuer_kuehl": "Kühlschrank",
    "waschmittelfach": "Waschmittelfach",
    "tastatur_auszug": "Tastaturauszug",
    "korb_oben": "Oberen Korb",
    "korb_unten": "Unteren Korb",
    "schublade": "Schublade",
    "ofentuer": "Backofentür",
    "fluegel": "Fenster",
    "vorhang": "Vorhang",
    "deckel": "Deckel",
    "kuppel": "Kuppel",
    "haube": "Haube",
    "tuer": "Tür",
}
SWITCH = ("wippe", "knebel", "taste")
# States of a model that no press changes.
PASSIVE = ("schmutz", "glimm", "anzeige")
# What a running device is called, by the start of the piece's name.
DEVICES = {
    "aquarium": "Aquariumlicht",
    "apothekenschrank": "Beleuchtung",
    "arcade": "Automat",
    "bad_spiegel": "Spiegellicht",
    "bett": "Leselicht",
    "dusche": "Licht",
    "gemaelde": "Bildlicht",
    "geschirrspueler": "Geschirrspüler",
    "holo": "Hologramm",
    "kaffeemaschine": "Kaffeemaschine",
    "kamin": "Kaminfeuer",
    "kleiderwand": "Beleuchtung",
    "kuehlschrank_getraenke": "Beleuchtung",
    "mikrowelle": "Mikrowelle",
    "pc_monitor": "Bildschirm",
    "pc_tower": "Computer",
    "regal_fein": "Beleuchtung",
    "schmuckvitrine": "Beleuchtung",
    "schreibtisch_": "Bildschirm",
    "schuhregal": "Beleuchtung",
    "spiegel": "Spiegellicht",
    "spielkonsole": "Konsole",
    "tiefkuehltruhe": "Beleuchtung",
    "toaster": "Toaster",
    "wand_neonschild": "Neonschild",
    "wasch": "Waschmaschine",
    "weinregal": "Beleuchtung",
}


def read(path: Path) -> dict:
    data = path.read_bytes()
    length = struct.unpack("<I", data[12:16])[0]
    return json.loads(data[20 : 20 + length])


def rotated(q: list, v: list) -> list:
    x, y, z, w = q
    tx, ty, tz = (2 * (y * v[2] - z * v[1]), 2 * (z * v[0] - x * v[2]), 2 * (x * v[1] - y * v[0]))
    return [
        v[0] + w * tx + y * tz - z * ty,
        v[1] + w * ty + z * tx - x * tz,
        v[2] + w * tz + x * ty - y * tx,
    ]


def box(gltf: dict, node: dict) -> tuple[list, list] | None:
    """Bounds of a part in the space of the piece."""
    if "mesh" not in node:
        return None
    lows, highs = [], []
    for prim in gltf["meshes"][node["mesh"]]["primitives"]:
        acc = gltf["accessors"][prim["attributes"]["POSITION"]]
        lows.append(acc["min"])
        highs.append(acc["max"])
    low = [min(v[i] for v in lows) for i in range(3)]
    high = [max(v[i] for v in highs) for i in range(3)]
    corners = [[(low, high)[i >> k & 1][k] for k in range(3)] for i in range(8)]
    scale, at = node.get("scale", [1, 1, 1]), node.get("translation", [0, 0, 0])
    turn = node.get("rotation", [0, 0, 0, 1])
    spots = [rotated(turn, [c[k] * scale[k] for k in range(3)]) for c in corners]
    spots = [[s[k] + at[k] for k in range(3)] for s in spots]
    return [min(s[k] for s in spots) for k in range(3)], [max(s[k] for s in spots) for k in range(3)]


def motion(part: str, e: dict) -> list | None:
    axis = e.get("achse_godot", [0, 1, 0])
    for key in ("oeffnen_grad", "kippen_grad", "drehen_grad"):
        if key in e:
            return [part, "dreh", axis, e[key]]
    if "heben_m" in e or "senken_m" in e:
        return [part, "weg", [0, round(e.get("heben_m", 0) - e.get("senken_m", 0), 4), 0]]
    if "schieben_m" in e:
        return [part, "weg", [round(abs(e["schieben_m"]) * a, 4) for a in axis]]
    return None


def spin(part: str, e: dict) -> list:
    blender = {"x": [1, 0, 0], "y": [0, 0, -1], "z": [0, 1, 0]}
    return [part, e.get("achse_godot", blender[e["dreht_achse"]]), e["drehen_s"]]


class Piece:
    """One piece of furniture: its parts and the controls made of them."""

    def __init__(self, path: Path, shift: list) -> None:
        self.id, self.shift = path.stem, shift
        gltf = read(path)
        self.extras, self.parts, self.boxes = {}, {}, {}
        for node in gltf["nodes"]:
            name, e = node.get("name", ""), node.get("extras", {})
            if name.endswith("_fern"):
                continue
            if name == self.id:
                self.extras, self.body = e, box(gltf, node)
            elif "teil" in e:
                self.parts[e["teil"]] = e
                self.boxes[e["teil"]] = box(gltf, node)
        self.glass = {m.get("name") for m in gltf.get("materials", []) if m.get("alphaMode") == "BLEND"}
        self.see_through = any(self._glazed(gltf, n) for n in gltf["nodes"])
        self.used: set[str] = set()
        self.out: list[dict] = []

    def _glazed(self, gltf: dict, node: dict) -> bool:
        part = str(node.get("extras", {}).get("teil", ""))
        if not part.startswith("tuer") or "mesh" not in node:
            return False
        prims = gltf["meshes"][node["mesh"]]["primitives"]
        names = {gltf["materials"][p["material"]].get("name") for p in prims if "material" in p}
        return bool(names & self.glass)

    def switched(self, part: str) -> bool:
        return bool(self.parts[part].get("umschaltbar"))

    def add(self, art: str, name: str, move=(), show=(), hide=(), turn=(), at="", ident="") -> None:
        parts = [*move, *show, *hide, *turn]
        main = at or parts[0]
        low, high = self.boxes[main] or ([0, 0, 0], [0, 0, 0])
        entry = {"id": ident or main, "art": art, "name": name}
        entry["an"] = bool(show) and self.parts[show[0]].get("standard_an", True) is not False
        entry["ort"] = [round((low[k] + high[k]) / 2 - self.shift[k], 3) for k in range(3)]
        moves = [m for m in (motion(p, self.parts[p]) for p in move) if m]
        turns = [spin(p, self.parts[p]) for p in turn]
        for key, value in (("bewegt", moves), ("zeigt", show), ("versteckt", hide), ("dreht", turns)):
            if value:
                entry[key] = list(value)
        self.used.update(parts)
        self.out.append(entry)

    def named(self, start: str) -> list[str]:
        return sorted(p for p in self.parts if p not in self.used and p.startswith(start))

    def controls(self) -> list[dict]:
        self._switch()
        self._hob()
        self._water()
        self._openings()
        self._device()
        return self.out

    def _switch(self) -> None:
        for part in SWITCH:
            if part in self.parts:
                self.add("licht", "Licht", [part], self.named("ring_licht"), at=part, ident="licht")

    def _hob(self) -> None:
        plates = sorted(p for p in self.parts if re.fullmatch(r"platte_\d+", p) and self.switched(p))
        for i, plate in enumerate(plates, 1):
            knob = [k for k in (f"regler_{i}",) if k in self.parts]
            name = f"Herdplatte {i}" if len(plates) > 1 else "Herdplatte"
            self.add("platte", name, knob, [plate], at=plate)
        if "ofen_an" in self.parts:
            door = "ofentuer" if "ofentuer" in self.parts else "ofen_an"
            self.add("ofen", "Backofen", self.named("regler_")[:1], ["ofen_an"], at=door, ident="ofen_an")

    def _water(self) -> None:
        jet = [p for p in ("wasserstrahl",) if p in self.parts]
        tap = [p for p in ("wasserhahn",) if p in self.parts]
        if jet and "spruearm" not in self.parts:
            shower = self.extras.get("interaktion") == "duschen"
            self.add("dusche" if shower else "wasser", "Wasser", tap, jet, at=(tap or jet)[0], ident="wasser")
        if "wasser_voll" in self.parts:
            self.add("wanne", "Wanne", show=["wasser_voll"])
        if "spuelung" in self.parts:
            self.add("druck", "Spülung", ["spuelung"])
        if "vorhang_zu" in self.parts:
            self.add("auf", "Vorhang", show=["vorhang_offen"], hide=["vorhang_zu"], at="vorhang_zu", ident="vorhang")

    def _openings(self) -> None:
        for start, name in OPENING.items():
            found = [p for p in self.named(start) if motion(p, self.parts[p])]
            pair = len(found) > 1 and start in ("vorhang", "tuer", "fluegel")
            if pair and {p[len(start) :] for p in found} == {"_l", "_r"} and start == "vorhang":
                self.add("auf", name, found)
                continue
            for part in found:
                self.add("auf", name, [part])

    def _device(self) -> None:
        rest = [p for p in sorted(self.parts) if p not in self.used and not p.startswith(PASSIVE)]
        if "spruearm" in rest:
            rest.remove("leuchte_licht")
        show = [p for p in rest if self.switched(p)]
        turn = [p for p in rest if "dreht_achse" in self.parts[p] and not p.startswith("zeiger")]
        move = [p for p in rest if p in ("drehknopf", "toast")]
        if "waesche_haengt" in show:
            self.add("waesche", "Wäsche", show=show)
        elif show or turn or move:
            lamp = any(k in self.id for k in ("leuchte", "lampe"))
            name = next((v for k, v in DEVICES.items() if self.id.startswith(k)), "")
            name = name or ("Licht" if lamp else "Gerät")
            self.add("geraet", name, move, show, turn=turn, at=[*show, *turn, *move][0], ident="geraet")

    def clock(self) -> list:
        return [spin(p, e) for p, e in sorted(self.parts.items()) if p.startswith("zeiger")]

    def goods(self) -> list[dict]:
        """Things on the piece: [model, x, y, z, turn, carried by, state, tilt, hidden inside]."""
        plan = json.loads(self.extras.get("zubehoer_json", "{}"))
        doors = [p for p in self.parts if p.startswith("tuer")]
        out = []
        for name, x, y, z, turn, by, state, *tilt in plan.get("stuecke", []):
            if not (THINGS / f"{name}.glb").is_file():
                sys.exit(f"{self.id}: {name} is missing in {THINGS}")
            drawer = by.startswith(("schublade", "korb"))
            inside = bool(doors) and not self.see_through and by == "" and self._within(x, z, -y)
            out.append([name, x, z, round(-y, 4), turn, by, state, *(tilt or [0]), drawer or inside])
        return out

    def _within(self, x: float, y: float, z: float) -> bool:
        low, high = self.body
        return low[0] < x < high[0] and low[1] <= y < high[1] - 0.05 and low[2] < z < high[2]


def collect() -> tuple[dict, dict]:
    controls, goods = {}, {}
    catalog = {m["id"]: m for m in json.loads(CATALOG.read_text(encoding="utf-8"))}
    shared = [m for m in catalog.values() if m["ordner"] != MODELS.name]
    paths = [*MODELS.glob("*.glb"), *(MODELS.parent / m["ordner"] / f"{m['id']}.glb" for m in shared)]
    for path in sorted(paths, key=lambda p: p.stem):
        piece = Piece(path, catalog.get(path.stem, {}).get("versatz", [0, 0, 0]))
        found = piece.controls()
        if found:
            controls[piece.id] = found
        entry = {}
        if piece.goods():
            entry["stuecke"] = piece.goods()
        if piece.clock():
            entry["uhr"] = piece.clock()
        hidden = [p for p in piece.parts if piece.parts[p].get("standard_an") is False]
        if hidden:
            entry["aus"] = sorted(hidden)
        if entry:
            goods[piece.id] = entry
    return controls, goods


def text(data: dict) -> str:
    rows = [f" {json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}" for k, v in data.items()]
    return "{\n" + ",\n".join(rows) + "\n}\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    stale = 0
    for path, data in zip((CONTROLS, GOODS), collect()):
        new = text(data)
        if args.check:
            if not path.is_file() or path.read_text(encoding="utf-8") != new:
                print(f"outdated: {path.relative_to(REPO)}")
                stale = 1
        else:
            path.write_text(new, encoding="utf-8")
            print(f"{path.relative_to(REPO)}: {len(data)} pieces")
    return stale


if __name__ == "__main__":
    sys.exit(main())
