#!/usr/bin/env python3
"""Reads the shop data out of the models and writes what the shop rules need (native/rust/src/einkauf):

raeume.json  per house: sales room, shop door and, if the house has `laden_json`, its furnished plan
waren.json   per ware: size, stack height, placeholder shape and whether a model exists

Run after every import of houses, shop furniture or wares: python3 -B tools/dev/shop_rooms.py
Format of the extras: `laden_json`, `warenplaetze_json`, `ware_json`, `einrichtung_json`
(Blender metres, z up; written here as Godot x, y up, z = -y, angles unchanged).
"""

import json
import math
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "assets/models"
OUT = ROOT / "native/rust/src/einkauf"
ITEMS = ROOT / "native/rust/src/leben/gegenstaende.json"
SALES = ("laden", "verkauf")
# Kinds of shops as the models call them and as the game does.
KINDS = {"vollmarkt": "supermarkt"}
MIN_AREA = 9.0
MAX_AREA = 350.0
MIN_WIDTH = 2.4
# Pubs with a small guest room; their counters are in sim/nightlife.rs.
PUBS = ("altstadt/haus_bar", "kulturmeile/jazzclub")
# Rooms of these units are no shops although their type says so.
NO_SHOP = ("autohaus", "studio", "bad", "bude", "notaufnahme", "reisezentrum", "shop")
GROUP = {
    # group: shape, width, depth, height, stack
    "backwaren": ("laib", 0.16, 0.10, 0.08, 1),
    "obst": ("kugel", 0.09, 0.09, 0.09, 2),
    "gemuese": ("kugel", 0.10, 0.10, 0.09, 2),
    "kuehl": ("karton", 0.10, 0.08, 0.16, 1),
    "kaese": ("keil", 0.16, 0.12, 0.07, 1),
    "fleisch": ("laib", 0.18, 0.10, 0.06, 1),
    "getraenke": ("flasche", 0.08, 0.08, 0.26, 1),
    "wein": ("flasche", 0.09, 0.09, 0.32, 1),
    "trocken": ("karton", 0.13, 0.07, 0.20, 1),
    "suess": ("beutel", 0.14, 0.06, 0.14, 1),
    "feinkost": ("glas", 0.09, 0.09, 0.13, 1),
    "drogerie": ("flasche", 0.08, 0.06, 0.18, 1),
    "apotheke": ("karton", 0.11, 0.05, 0.08, 2),
    "blumen": ("strauss", 0.24, 0.24, 0.42, 1),
    "lesen": ("buch", 0.15, 0.04, 0.22, 1),
    "spielzeug": ("karton", 0.22, 0.16, 0.20, 1),
    "baumarkt": ("karton", 0.20, 0.16, 0.18, 1),
    "technik": ("karton", 0.18, 0.10, 0.18, 1),
    "tier": ("beutel", 0.18, 0.09, 0.24, 1),
}
OWN = {
    "klopapier": ("karton", 0.30, 0.20, 0.24, 1),
    "waschmittel": ("karton", 0.22, 0.12, 0.28, 1),
    "pizza_tk": ("karton", 0.28, 0.05, 0.28, 1),
    "kartoffeln": ("beutel", 0.26, 0.18, 0.22, 1),
    "salat": ("kugel", 0.20, 0.20, 0.16, 1),
    "karotte": ("laib", 0.18, 0.05, 0.05, 2),
    "banane": ("laib", 0.18, 0.08, 0.06, 2),
    "kuchen": ("keil", 0.14, 0.12, 0.08, 1),
    "seife": ("karton", 0.09, 0.06, 0.04, 3),
    "zahnpasta": ("karton", 0.18, 0.04, 0.05, 3),
    "eier": ("karton", 0.24, 0.10, 0.07, 3),
    "butter": ("karton", 0.11, 0.07, 0.05, 3),
    "joghurt": ("glas", 0.08, 0.08, 0.09, 2),
    "dosentomaten": ("glas", 0.08, 0.08, 0.11, 2),
    "kaffee_dose": ("glas", 0.07, 0.07, 0.13, 2),
    "teddy": ("kugel", 0.24, 0.20, 0.30, 1),
    "ball": ("kugel", 0.22, 0.22, 0.22, 1),
    "quietscheente": ("kugel", 0.10, 0.10, 0.10, 1),
    "farbeimer": ("glas", 0.22, 0.22, 0.24, 1),
    "pinsel": ("laib", 0.05, 0.03, 0.22, 1),
    "leine": ("beutel", 0.14, 0.05, 0.16, 1),
    "taschenlampe": ("flasche", 0.05, 0.05, 0.16, 1),
}


def gltf(path: Path) -> dict:
    with path.open("rb") as f:
        if f.read(4) != b"glTF":
            sys.exit(f"{path}: no GLB (git lfs pull?)")
        f.read(8)
        length = struct.unpack("<I", f.read(4))[0]
        f.read(4)
        return json.loads(f.read(length))


def extras(doc: dict) -> dict:
    out = {}
    for node in doc.get("nodes", []):
        for key, raw in (node.get("extras") or {}).items():
            if key not in out:
                out[key] = raw
    return out


def field(ex: dict, key: str):
    raw = ex.get(key)
    return json.loads(raw) if isinstance(raw, str) and raw else raw


def r(v: float) -> float:
    return round(float(v), 3)


def sales_room(ex: dict) -> dict | None:
    """The largest ground-floor sales room behind a shop door on the front. None in a house whose
    own furniture is no shop: shelves on top of its desks and tables would not fit."""
    if "einrichtung_json" in ex and "laden_json" not in ex:
        return None
    best = None
    rooms = field(ex, "raeume") or []
    if "laden_json" in ex:
        rooms = whole_shop(rooms) or rooms
    for room in rooms:
        if room.get("typ") not in SALES or room.get("etage", 0) != 0:
            continue
        if any(room.get("einheit", "") == n for n in NO_SHOP):
            continue
        (x0, x1), (y0, y1) = room["x"], room["y"]
        area = (x1 - x0) * (y1 - y0)
        door = None
        for e in field(ex, "eingaenge_json") or []:
            pos = [e["x"], e["y"]]
            if e.get("art") == "laden" and x0 < pos[0] < x1 and pos[1] > y1 - 0.6:
                door = [r(pos[0]), r(-pos[1]), r(e.get("breite_m", 1.0))]
                break
        if door is None or x1 - x0 < MIN_WIDTH or not MIN_AREA <= area <= MAX_AREA or (best and best["flaeche"] >= area):
            continue
        rect = [r(x0), r(-y1), r(x1), r(-y0)]
        best = {"raum": rect, "boden": r(room.get("boden_z", 0.25)), "tuer": door, "flaeche": area}
    if best:
        del best["flaeche"]
        best["ganz"] = "kabine" not in str(ex.get("aufzuege", ""))
    return best


def whole_shop(rooms: list) -> list:
    """All sales rooms of the ground floor as one: a furnished shop reaches around its stairs."""
    all_ = [q for q in rooms if q.get("typ") in SALES and q.get("etage", 0) == 0]
    if len(all_) < 2:
        return []
    hull = {a: [min(q[a][0] for q in all_), max(q[a][1] for q in all_)] for a in ("x", "y")}
    return [{"etage": 0, "typ": all_[0]["typ"], "boden_z": all_[0].get("boden_z", 0.25)} | hull]


def turned(at: list, lx: float, ly: float) -> tuple[float, float]:
    """Blender point (lx, ly) of a piece standing at `at` [.., x, y, z, grad]."""
    a = math.radians(at[5])
    return (
        at[2] + lx * math.cos(a) - ly * math.sin(a),
        at[3] + lx * math.sin(a) + ly * math.cos(a),
    )


def point(p: list | None) -> list | None:
    return [r(p[0]), r(-p[1]), r(p[3])] if p else None


def furnished(ex: dict, room: dict, slots: dict) -> list[dict]:
    """The plans of a house with `laden_json`, one per shop, in the format of `einkauf/plan.rs`."""
    raw = field(ex, "laden_json")
    fit = field(ex, "einrichtung_json")
    if not raw or not fit:
        return []
    parts, places = fit["teile"], fit["orte"]
    out = []
    for shop in raw if isinstance(raw, list) else [raw]:
        plan = {"art": KINDS.get(shop["art"], shop["art"]), "raum": room["raum"], "boden": room["boden"], "tuer": room["tuer"]}
        shelves, tills, cabins, baskets = [], [], [], []
        for shelf in shop.get("regale", []):
            at = places[shelf["ort"]]
            if at[1] != 0 and not room["ganz"]:
                continue  # the upper floors come and go with the lift
            for i, slot in enumerate(slots.get(parts[at[0]], [])):
                fill = shelf["faecher"][i] if i < len(shelf["faecher"]) else -1
                if fill < 0:
                    continue
                x, y = turned(at, slot["x"], slot["y"])
                shelves.append({
                    "x": r(x), "y": r(at[4] + slot["z"]), "z": r(-y), "grad": r(at[5] + slot.get("grad", 0.0)),
                    "breite": slot["breite"], "tiefe": slot["tiefe"], "hoehe": slot["hoehe"],
                    "art": slot["art"], "neig": slot.get("neig", 0.0), "ware": shop["waren"][fill],
                    "bedient": any(b["ort"] == shelf["ort"] for b in shop.get("bedienung", [])),
                })
        for till in shop.get("kassen", []):
            at = places[till["ort"]]
            entry = {"art": till["art"], "x": r(at[2]), "z": r(-at[3]), "grad": r(at[5]),
                "kunde": point(till["kunde"]), "personal": point(till.get("personal"))}
            if entry not in tills:
                tills.append(entry)
        for c in shop.get("umkleiden", []):
            cabins.append([r(c["x"]), r(-c["y"]), r(c["grad"])])
        for w in shop.get("wagen", []):
            at = places[w["ort"]]
            baskets.append([r(at[2]), r(-at[3]), r(at[5])])
        plan.update(moebel=[], faecher=shelves, kassen=tills, kabinen=cabins, koerbe=baskets)
        out.append(plan)
    return out


def write(path: Path, data: dict) -> None:
    rows = [f"\t{json.dumps(k)}: {json.dumps(v, ensure_ascii=False)}" for k, v in sorted(data.items())]
    path.write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8")
    print(f"{path.relative_to(ROOT)}: {len(data)}")


def wares() -> dict:
    out = {}
    for item in json.loads(ITEMS.read_text(encoding="utf-8")):
        if not item.get("gruppe"):
            continue
        shape, w, d, h, stack = OWN.get(item["id"], GROUP[item["gruppe"]])
        out[item["id"]] = {"form": shape, "b": w, "t": d, "h": h, "stapel": stack}
    out["platte"] = {"form": "buch", "b": 0.31, "t": 0.04, "h": 0.31, "stapel": 1}
    for path in sorted((MODELS / "waren").glob("*.glb")):
        doc = gltf(path)
        size = field(extras(doc), "ware_json") or box(doc)
        entry = {"form": "modell", "b": r(size["breite"]), "t": r(size["tiefe"]), "h": r(size["hoehe"])}
        out[path.stem] = entry | {"stapel": int(size.get("stapel", 1))}
    return out


def box(doc: dict) -> dict:
    """Size of a ware without `ware_json` from its mesh bounds."""
    lo, hi = [math.inf] * 3, [-math.inf] * 3
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            lo = [min(a, b) for a, b in zip(lo, acc["min"])]
            hi = [max(a, b) for a, b in zip(hi, acc["max"])]
    return {"breite": hi[0] - lo[0], "hoehe": hi[1] - lo[1], "tiefe": hi[2] - lo[2]}


def main() -> None:
    slots, houses = {}, {}
    for path in sorted(MODELS.rglob("*.glb")):
        ex = extras(gltf(path))
        if "warenplaetze_json" in ex:
            slots[path.stem] = field(ex, "warenplaetze_json")
        if "raeume" in ex:
            houses[path.relative_to(MODELS).with_suffix("").as_posix()] = ex
    rooms = {}
    for key, ex in houses.items():
        room = sales_room(ex)
        if room and key not in PUBS:
            plans = furnished(ex, room, slots)
            rooms[key] = room | ({"plaene": plans} if plans else {})
    OUT.mkdir(parents=True, exist_ok=True)
    write(OUT / "raeume.json", rooms)
    write(OUT / "waren.json", wares())


if __name__ == "__main__":
    main()
