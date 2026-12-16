#!/usr/bin/env python3
"""Copies the tuning parts and per-car fit data from the Blender pipeline into the game.

Usage: uebernehmen.py <blender assets folder>
Writes assets/models/fahrzeuge/tuning/teile/<part>.glb and
assets/models/fahrzeuge/tuning/<vehicle>.json = {"sockets": {...}, "teile": {...}} for every car
that has an export/Vehicle_<id>_tuning.json and a game model in assets/models/fahrzeuge/.
"""
import json
import pathlib
import shutil
import subprocess
import sys

GAME = pathlib.Path(__file__).resolve().parents[2]
MODELS = GAME / "assets/models/fahrzeuge"
OUT = MODELS / "tuning"


def main(source):
    src = pathlib.Path(source)
    (OUT / "teile").mkdir(parents=True, exist_ok=True)
    for glb in sorted((src / "nivocity-tuning/export/einzeln").glob("*.glb")):
        shutil.copy2(glb, OUT / "teile" / glb.name)
    reader = pathlib.Path(__file__).with_name("sockets_lesen.py")
    count = 0
    for fit in sorted(src.glob("nivocity-*/export/Vehicle_*_tuning.json")):
        vehicle = fit.name[len("Vehicle_"):-len("_tuning.json")]
        if not (MODELS / f"{vehicle}.glb").exists():
            continue
        full = fit.with_name(f"Vehicle_{vehicle}.glb")
        sockets = json.loads(subprocess.check_output([sys.executable, "-I", str(reader), str(full)]))
        teile = json.loads(fit.read_text())["teile"]
        data = {"fahrzeug": vehicle, "sockets": sockets, "teile": teile}
        (OUT / f"{vehicle}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
        count += 1
    print(f"{count} Fahrzeuge, {len(list((OUT / 'teile').glob('*.glb')))} Teile")


if __name__ == "__main__":
    main(sys.argv[1])
