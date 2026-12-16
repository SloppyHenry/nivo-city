#!/usr/bin/env python3
"""Copies the tuning parts and per-car fit data from the Blender pipeline into the game.

Usage: uebernehmen.py <blender assets folder>
Writes assets/models/fahrzeuge/tuning/teile/<part>.glb and
assets/models/fahrzeuge/tuning/<vehicle>.json = {"fahrzeug", "teile"} for every car that has an
export/Vehicle_<id>_tuning.json and a game model in assets/models/fahrzeuge/. Sockets and plates
are nodes of the game model itself (SOCKET_*, Plate_Front/Plate_Rear).
"""
import json
import pathlib
import shutil
import sys

GAME = pathlib.Path(__file__).resolve().parents[2]
MODELS = GAME / "assets/models/fahrzeuge"
OUT = MODELS / "tuning"


def main(source):
    src = pathlib.Path(source)
    (OUT / "teile").mkdir(parents=True, exist_ok=True)
    for glb in sorted((src / "nivocity-tuning/export/einzeln").glob("*.glb")):
        shutil.copy2(glb, OUT / "teile" / glb.name)
    count = 0
    for fit in sorted(src.glob("nivocity-*/export/Vehicle_*_tuning.json")):
        vehicle = fit.name[len("Vehicle_"):-len("_tuning.json")]
        if not (MODELS / f"{vehicle}.glb").exists():
            continue
        teile = json.loads(fit.read_text())["teile"]
        data = {"fahrzeug": vehicle, "teile": teile}
        (OUT / f"{vehicle}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
        count += 1
    print(f"{count} Fahrzeuge, {len(list((OUT / 'teile').glob('*.glb')))} Teile")


if __name__ == "__main__":
    main(sys.argv[1])
