#!/usr/bin/env python3
"""Copies the tuning parts from the Blender pipeline into the game.

Usage: uebernehmen.py <export/spiel folder of the parts project>
Writes to assets/models/fahrzeuge/tuning/, for every car the workshop sells (AUTOS in
native/rust/src/leben/tuning_garage.rs):
  <vehicle>.glb   all body parts of this car, one mesh per part id, in the car's own frame
  <vehicle>.json  which part belongs to which slot and joint (see CarParts), rim sizes
and teile/<rim>.glb for the rims, which fit every car.
"""
import json
import pathlib
import re
import shutil
import sys

GAME = pathlib.Path(__file__).resolve().parents[2]
MODELS = GAME / "assets/models/fahrzeuge"
OUT = MODELS / "tuning"


def cars():
    text = (GAME / "native/rust/src/leben/tuning_garage.rs").read_text()
    table = text[text.index("pub const AUTOS"):]
    table = table[:table.index("];")]
    first = re.search(r'MODELL: &str = "(\w+)"', (GAME / "native/rust/src/leben/eigenes_auto.rs").read_text())
    return [first.group(1), *re.findall(r'\("(\w+)"', table)]


def main(source):
    src = pathlib.Path(source)
    (OUT / "teile").mkdir(parents=True, exist_ok=True)
    count = 0
    for vehicle in cars():
        if not (MODELS / f"{vehicle}.glb").exists():
            sys.exit(f"{vehicle}: no game model")
        data = json.loads((src / f"{vehicle}.json").read_text())
        text = json.dumps(data, ensure_ascii=False, indent=1)
        (OUT / f"{vehicle}.json").write_text(text + "\n")
        shutil.copy2(src / f"{vehicle}.glb", OUT / f"{vehicle}.glb")
        count += 1
    rims = sorted((src / "teile").glob("*.glb"))
    for glb in rims:
        shutil.copy2(glb, OUT / "teile" / glb.name)
    print(f"{count} Fahrzeuge, {len(rims)} Felgen")


if __name__ == "__main__":
    main(sys.argv[1])
