"""GET /api/netz/original: der generierte Plan ohne deine Änderungen (Vorher-Ansicht).

Startet Godot headless mit `-- ohne` (siehe tools/dev/street_editor_export.gd) und legt das Ergebnis
als data/netz_original.json ab; es wird nur neu gebaut, wenn der Straßenplan neuer ist.
"""
import os
import subprocess
from pathlib import Path

HIER = Path(__file__).resolve().parent
PROJEKT = HIER.parent.parent
ZIEL = HIER / "data" / "netz_original.json"
PLAN = PROJEKT / "resources" / "city" / "street_plan.json"
EXPORT = "res://tools/dev/street_editor_export.gd"


def bauen() -> bytes:
    if not ZIEL.exists() or ZIEL.stat().st_mtime < PLAN.stat().st_mtime:
        godot = os.environ.get("GODOT", "godot")
        lauf = subprocess.run(
            [godot, "--headless", "--path", str(PROJEKT), "-s", EXPORT, "--", "ohne", f"out:{ZIEL}"],
            capture_output=True, text=True, timeout=600,
        )
        if lauf.returncode != 0 or not ZIEL.exists():
            raise RuntimeError(lauf.stdout[-2000:] + lauf.stderr[-2000:])
    return ZIEL.read_bytes()


def behandle(handler, methode: str) -> bool:
    if handler.path.split("?")[0] != "/api/netz/original":
        return False
    try:
        handler._antwort(200, bauen())
    except Exception as e:  # noqa: BLE001
        handler._fehler(500, f"Export fehlgeschlagen:\n{e}")
    return True
