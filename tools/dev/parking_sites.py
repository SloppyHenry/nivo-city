#!/usr/bin/env python3
"""Collects bays, barriers and lanes of the parking models for the server, which has no models.

Usage: python3 tools/dev/parking_sites.py [folder] [group]
Reads the root extras (`parkfelder_json`, `parkanlage_json`) of every GLB in the folder (default
assets/models/parken) and puts them into native/rust/src/parking/parking_sites.json, in place
of what the file has of that group. A drive-in cinema is free and gets no barriers. A model that is
part of another one (`teil_von`) and has no barriers of its own is left out: its bays are in both.
"""
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "native/rust/src/parking/parking_sites.json"


def extras(path: Path) -> dict:
    data = path.read_bytes()
    gltf = json.loads(data[20 : 20 + struct.unpack("<I", data[12:16])[0]])
    return next((n["extras"] for n in gltf["nodes"] if "parkfelder_json" in n.get("extras", {})), {})


def loads(value):
    return json.loads(value) if isinstance(value, str) else value


def layout(e: dict) -> dict:
    site = loads(e.get("parkanlage_json", "{}"))
    free = site.get("art") == "autokino"
    barriers = [] if free else [{k: b[k] for k in ("art", "at", "breite_m")} for b in site.get("schranken", [])]
    lanes = {} if free else {k: {"richtung": v["richtung"]} for k, v in site.get("fahrspuren", {}).items()}
    return {
        "felder": loads(e["parkfelder_json"]),
        "anlage": {
            "zugelassene_hoehe_m": site.get("zugelassene_hoehe_m", e.get("max_hoehe_m")),
            "schranken": barriers,
            "fahrspuren": lanes,
        },
    }


def main() -> None:
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets/models/parken"
    group = sys.argv[2] if len(sys.argv) > 2 else "parken"
    known = json.loads(OUT.read_text()) if OUT.exists() else {}
    out = {k: v for k, v in known.items() if not k.startswith(f"{group}/")}
    for path in sorted(folder.glob("*.glb")):
        e = extras(path)
        if not e or (e.get("teil_von") and "eingaenge_json" not in e):
            continue
        out[f"{group}/{path.stem}"] = layout(e)
    lines = [f" {json.dumps(k)}: {json.dumps(v, separators=(',', ':'))}" for k, v in out.items()]
    OUT.write_text("{\n" + ",\n".join(lines) + "\n}\n")
    print(f"{len(out)} models, {sum(len(v['felder']) for v in out.values())} bays")


if __name__ == "__main__":
    main()
