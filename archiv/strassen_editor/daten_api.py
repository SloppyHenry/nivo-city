"""Kleine JSON-Datenspeicher für den Editor (Viertel, Licht & Schilder, Spielorte).

GET/POST /api/daten/<name>  mit name in DATEIEN; Dateien liegen neben dem Straßenplan.
Das Spiel liest sie noch nicht.
"""
import json
from pathlib import Path

PROJEKT = Path(__file__).resolve().parent.parent.parent
CITY = PROJEKT / "resources" / "city"
DATEIEN = {
    "viertel": CITY / "street_plan.districts.json",
    "props": CITY / "street_plan.props.json",
    "spots": CITY / "street_plan.spots.json",
}
LEER = {"viertel": {"version": 1, "viertel": []}, "props": {"version": 1, "props": []},
        "spots": {"version": 1, "spots": []}}
MAX_BYTES = 20 * 1024 * 1024


def behandle(handler, methode: str) -> bool:
    pfad = handler.path.split("?")[0]
    if not pfad.startswith("/api/daten/"):
        return False
    name = pfad[len("/api/daten/"):]
    if name not in DATEIEN:
        handler._fehler(404, "unbekannt")
        return True
    datei = DATEIEN[name]
    if methode == "GET":
        try:
            doc = json.loads(datei.read_text("utf-8")) if datei.exists() else LEER[name]
        except (OSError, json.JSONDecodeError):
            doc = LEER[name]
        handler._antwort(200, json.dumps(doc, ensure_ascii=False).encode("utf-8"))
        return True
    try:
        laenge = int(handler.headers.get("Content-Length", "0"))
        if laenge > MAX_BYTES:
            raise ValueError("zu groß")
        doc = json.loads(handler.rfile.read(laenge))
        liste = doc.get(name) if isinstance(doc, dict) else None
        if not isinstance(liste, list):
            raise ValueError(f"erwartet {{\"version\": 1, \"{name}\": [...]}}")
        datei.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", "utf-8")
        handler._antwort(200, b'{"ok": true}')
    except ValueError as e:
        handler._fehler(400, str(e))
    except Exception as e:  # noqa: BLE001
        handler._fehler(500, str(e))
    return True
