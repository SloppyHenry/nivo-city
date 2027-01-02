#!/usr/bin/env python3
"""Reads the shop data out of the models and writes what the shop rules need (native/rust/src/einkauf):

raeume.json  per house: sales room, shop door and, if the house has `laden_json`, its furnished plan
stuecke.json per piece of `ausstattung.json`: outline, compartments, seats, where people stand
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
KINDS = {
    "biomarkt": "bioladen",
    "blumenladen": "blumen",
    "fischladen": "fisch",
    "kaeseladen": "kaese",
    "metzgerei": "metzger",
    "obstladen": "obst",
    "schuhladen": "schuhe",
    "spaeti": "lebensmittel",
    "sportladen": "sport",
    "vollmarkt": "supermarkt",
    "weinhandlung": "wein",
}
# Goods of the models that the game sells under another name (clothes: pieces the avatar can wear).
SOLD_AS = {
    "hundeleine": "leine",
    "kleid_gefaltet": "sport_hoodie_gruen",
    "kleid_hose_gefaltet": "sport_shorts_grau",
    "kleid_muetze": "sport_cap_rot",
    "kleid_oberteil": "sport_hoodie_gruen",
    "kleid_schuhe": "sport_laufschuhe_gruen",
    "kleid_shorts": "sport_shorts_grau",
    "kleid_top": "sport_shirt_rot",
}
MIN_AREA = 9.0
MAX_AREA = 350.0
MIN_WIDTH = 2.4
# Pubs with a small guest room; their counters are in sim/nightlife.rs.
PUBS = ("altstadt/haus_bar", "kulturmeile/jazzclub")
# Rooms of these units are no shops although their type says so.
NO_SHOP = ("autohaus", "studio", "bad", "bude", "notaufnahme", "reisezentrum", "shop")
# Shops whose rooms are furnished by the chosen business (`ausstattung.rs`), not by the model.
REFIT = ("stadtbauten/gruenderzeit",)
REFIT_ROOMS = ("laden", "verkauf", "diner", "lounge", "saal")
# Entries that stay as they are: these models have furniture of their own by now, but no goods
# the game sells on it.
KEPT = ("kulturmeile/plattenladen", "little_italy/tenement_schmal")
# Half the way from the hinge of an inner door to the wall it hangs in (m).
AT_WALL = 0.6
# What reaches into the room only as free floor: depth of the thing itself (m).
FLAT = {"nacht_dartscheibe": 0.12}
GROUP = {
    # group: shape, width, depth, height, stack
    "backwaren": ("laib", 0.16, 0.10, 0.08, 1),
    "obst": ("kugel", 0.09, 0.09, 0.09, 2),
    "gemuese": ("kugel", 0.10, 0.10, 0.09, 2),
    "kuehl": ("karton", 0.10, 0.08, 0.16, 1),
    "kaese": ("keil", 0.16, 0.12, 0.07, 1),
    "fleisch": ("laib", 0.18, 0.10, 0.06, 1),
    "getraenke": ("flasche", 0.08, 0.08, 0.26, 1),
    "kasten": ("karton", 0.40, 0.30, 0.30, 1),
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
    "fisch": ("laib", 0.24, 0.10, 0.06, 1),
    "tk": ("karton", 0.18, 0.06, 0.22, 1),
    "garten": ("beutel", 0.16, 0.10, 0.20, 1),
    "sport": ("karton", 0.20, 0.16, 0.20, 1),
    "optik": ("karton", 0.14, 0.05, 0.05, 1),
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


def refit(doc: dict, ex: dict) -> dict | None:
    """All rooms of the shop at street level, each with its own door to the street."""
    out = []
    for room in field(ex, "raeume") or []:
        if room.get("typ") not in REFIT_ROOMS or room.get("etage", 0) != 0:
            continue
        (x0, x1), (y0, y1) = room["x"], room["y"]
        for e in field(ex, "eingaenge_json") or []:
            if e.get("art") == "laden" and x0 < e["x"] < x1 and e["y"] > y1 - 0.6:
                door = [r(e["x"]), r(-e["y"]), r(e.get("breite_m", 1.0))]
                rect = [r(x0), r(-y1), r(x1), r(-y0)]
                out.append({"raum": rect, "boden": r(room.get("boden_z", 0.25)), "tuer": door, "gaenge": ways(doc, rect)})
                break
    if not out:
        return None
    out.sort(key=lambda q: -(q["raum"][2] - q["raum"][0]) * (q["raum"][3] - q["raum"][1]))
    return out[0] | {"ganz": "kabine" not in str(ex.get("aufzuege", "")), "neu": True, "weitere": out[1:]}


def ways(doc: dict, rect: list) -> list:
    """Middles of the inner doors in the walls of `rect` on the ground floor (x, z)."""
    out = []
    for node in doc.get("nodes", []):
        if "_tuer_e0_" not in node.get("name", "") or "mesh" not in node:
            continue
        at = node.get("translation", [0, 0, 0])
        acc = [doc["accessors"][p["attributes"]["POSITION"]] for p in doc["meshes"][node["mesh"]]["primitives"]]
        x = at[0] + (min(a["min"][0] for a in acc) + max(a["max"][0] for a in acc)) / 2
        z = at[2] + (min(a["min"][2] for a in acc) + max(a["max"][2] for a in acc)) / 2
        if rect[0] - AT_WALL < x < rect[2] + AT_WALL and rect[1] - AT_WALL < z < rect[3] + AT_WALL:
            out.append([r(x), r(z)])
    return out


def texts(value) -> list[str]:
    """All text values in nested JSON data."""
    if isinstance(value, str):
        return [value]
    inner = value.values() if isinstance(value, dict) else value if isinstance(value, list) else []
    return [name for one in inner for name in texts(one)]


def pieces(models: dict) -> dict:
    """Outline [x0, z0, x1, z1], height, compartments, seats and standing places of the furniture."""
    fits = json.loads((OUT / "ausstattung.json").read_text(encoding="utf-8"))
    names = set(texts(list(fits.values())))
    out = {}
    for name in sorted(names):
        doc = gltf(models[name])
        ex = extras(doc)
        lo, hi = bounds(doc)
        if name in FLAT:
            lo[2] = hi[2] - FLAT[name]
        entry = {"rand": [r(lo[0]), r(lo[2]), r(hi[0]), r(hi[2])], "unten": r(lo[1]), "hoehe": r(hi[1])}
        if slots := field(ex, "warenplaetze_json"):
            entry["platz"] = [
                {k: q[k] for k in ("breite", "tiefe", "hoehe", "art")}
                | {"x": q["x"], "y": q["z"], "z": -q["y"], "grad": q.get("grad", 0.0), "neig": q.get("neig", 0.0), "gruppe": q.get("gruppe", "")}
                for q in slots
            ]
        if stand := field(ex, "stand_json"):
            entry |= {k: [stand[k][0], -stand[k][1], stand[k][3]] for k in ("kunde", "personal") if stand.get(k)}
        night = (field(ex, "nachtleben_json") or {}).get("innen", [])
        for q in night:
            if q["art"] == "kasse":
                entry |= {"personal": [q["x"], -q["y"], q["rot"]], "kunde": [q["x"], r(-q["y"] - 1.6), q["rot"] + 180]}
        seats = [[q["x"], q["z"], -q["y"], q["rot"]] for q in night if q["art"] == "sitz"]
        if seat := field(ex, "sitz_json"):
            seats = [[0.0, seat["hoehe_m"], 0.0, 0.0]]
        if seats:
            entry["sitz"] = seats
        out[name] = entry
    return out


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
                    "art": slot["art"], "neig": slot.get("neig", 0.0), "ware": SOLD_AS.get(shop["waren"][fill], shop["waren"][fill]),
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
    for path in sorted((MODELS / "innen/waren").glob("*.glb")):
        if path.stem not in out:
            continue
        doc = gltf(path)
        size = field(extras(doc), "ware_json") or box(doc)
        entry = {"form": "modell", "b": r(size["breite"]), "t": r(size["tiefe"]), "h": r(size["hoehe"])}
        out[path.stem] = entry | {"stapel": int(size.get("stapel", 1))}
    return out


def bounds(doc: dict) -> tuple[list, list]:
    """Corners of all meshes but the far stage (x, y up, z)."""
    lo, hi = [math.inf] * 3, [-math.inf] * 3
    for mesh in doc.get("meshes", []):
        if mesh.get("name", "").endswith("_fern"):
            continue
        for prim in mesh["primitives"]:
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            lo = [min(a, b) for a, b in zip(lo, acc["min"])]
            hi = [max(a, b) for a, b in zip(hi, acc["max"])]
    return lo, hi


def box(doc: dict) -> dict:
    """Size of a ware without `ware_json` from its mesh bounds."""
    lo, hi = bounds(doc)
    return {"breite": hi[0] - lo[0], "hoehe": hi[1] - lo[1], "tiefe": hi[2] - lo[2]}


def main() -> None:
    slots, houses, models = {}, {}, {}
    for path in sorted(MODELS.rglob("*.glb")):
        doc = gltf(path)
        ex = extras(doc)
        if "innen" in path.parts:
            models[path.stem] = path
        if "warenplaetze_json" in ex:
            slots[path.stem] = field(ex, "warenplaetze_json")
        if "raeume" in ex:
            houses[path.relative_to(MODELS).with_suffix("").as_posix()] = ex
    rooms = {key: refit(gltf(MODELS / f"{key}.glb"), houses[key]) for key in REFIT}
    before = json.loads((OUT / "raeume.json").read_text(encoding="utf-8"))
    rooms |= {key: before[key] for key in KEPT}
    for key, ex in houses.items():
        if key in rooms:
            continue
        room = sales_room(ex)
        if room and key not in PUBS:
            plans = furnished(ex, room, slots)
            rooms[key] = room | ({"plaene": plans} if plans else {})
    OUT.mkdir(parents=True, exist_ok=True)
    write(OUT / "raeume.json", rooms)
    write(OUT / "stuecke.json", pieces(models))
    write(OUT / "waren.json", wares())


if __name__ == "__main__":
    main()
