"""Versionen aller Editor-Dateien: speichern, auflisten, zurückspringen.

GET  /api/versionen                 Liste (neueste zuerst)
POST /api/versionen/speichern       {"name": "...", "overrides": {...} (optional: noch ungespeicherter Stand)}
POST /api/versionen/zurueck         {"id": "..."}  (sichert vorher den jetzigen Stand als „vor Zurückspringen“)

Ablage: tools/strassen_editor/data/versionen/<id>/ (nicht im Git). Dateien, die es zur
Zeit der Version nicht gab, werden beim Zurückspringen entfernt (die Sicherung davor hält sie).
"""
import json
import re
import shutil
import time
from pathlib import Path

import daten_api

HIER = Path(__file__).resolve().parent
ABLAGE = HIER / "data" / "versionen"
CITY = daten_api.CITY
DATEIEN = {
    "overrides": CITY / "street_plan.overrides.json",
    "buildings": CITY / "street_plan.buildings.json",
    "greenery": CITY / "street_plan.greenery.json",
    **daten_api.DATEIEN,
}
ID_MUSTER = re.compile(r"\d{8}-\d{6}(-\d+)?")


def _neue_id() -> str:
    basis = time.strftime("%Y%m%d-%H%M%S")
    kandidat, n = basis, 1
    while (ABLAGE / kandidat).exists():
        n += 1
        kandidat = f"{basis}-{n}"
    return kandidat


def speichere(name: str, overrides: object = None) -> dict:
    vid = _neue_id()
    ziel = ABLAGE / vid
    ziel.mkdir(parents=True)
    dateien = []
    for schluessel, pfad in DATEIEN.items():
        if schluessel == "overrides" and isinstance(overrides, dict):
            (ziel / pfad.name).write_text(json.dumps(overrides, ensure_ascii=False, indent=1) + "\n", "utf-8")
            dateien.append(pfad.name)
        elif pfad.is_file():
            shutil.copyfile(pfad, ziel / pfad.name)
            dateien.append(pfad.name)
    meta = {"id": vid, "name": name[:80], "zeit": time.strftime("%Y-%m-%d %H:%M:%S"), "dateien": dateien}
    (ziel / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=1), "utf-8")
    return meta


def liste() -> list:
    out = []
    if ABLAGE.is_dir():
        for ordner in sorted(ABLAGE.iterdir(), reverse=True):
            try:
                out.append(json.loads((ordner / "meta.json").read_text("utf-8")))
            except (OSError, json.JSONDecodeError):
                continue
    return out


def springe(vid: str) -> dict:
    if not ID_MUSTER.fullmatch(vid) or not (ABLAGE / vid / "meta.json").is_file():
        raise ValueError("Version nicht gefunden")
    sicherung = speichere("vor Zurückspringen")
    quelle = ABLAGE / vid
    for pfad in DATEIEN.values():
        if (quelle / pfad.name).is_file():
            shutil.copyfile(quelle / pfad.name, pfad)
        elif pfad.is_file():
            pfad.unlink()
    return {"ok": True, "sicherung": sicherung["id"]}


def behandle(handler, methode: str) -> bool:
    pfad = handler.path.split("?")[0]
    if not pfad.startswith("/api/versionen"):
        return False
    try:
        if pfad == "/api/versionen" and methode == "GET":
            handler._antwort(200, json.dumps(liste(), ensure_ascii=False).encode("utf-8"))
        elif pfad in ("/api/versionen/speichern", "/api/versionen/zurueck") and methode == "POST":
            laenge = int(handler.headers.get("Content-Length", "0"))
            if laenge > 20 * 1024 * 1024:
                raise ValueError("zu groß")
            body = json.loads(handler.rfile.read(laenge) or b"{}")
            if pfad.endswith("speichern"):
                antwort = speichere(str(body.get("name", "")).strip() or "ohne Namen", body.get("overrides"))
            else:
                antwort = springe(str(body.get("id", "")))
            handler._antwort(200, json.dumps(antwort, ensure_ascii=False).encode("utf-8"))
        else:
            handler._fehler(404, "unbekannt")
    except ValueError as e:
        handler._fehler(400, str(e))
    except Exception as e:  # noqa: BLE001
        handler._fehler(500, str(e))
    return True
