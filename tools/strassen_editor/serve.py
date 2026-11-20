#!/usr/bin/env python3
"""Lokaler Server für den Straßeneditor (docs/STRASSENEDITOR.md).

    python3 tools/strassen_editor/serve.py [--port 8765]

GET  /               Editor (Dateien aus diesem Ordner)
GET  /api/netz       data/netz.json (fehlt sie, wird zuerst exportiert)
POST /api/overrides  schreibt resources/city/street_plan.overrides.json
POST /api/pruefen    Godot-Export + Regelprüfung, Antwort: neue netz.json
/api/gebaeude*  Gebäude-Editor (gebaeude_api.py)

Nur 127.0.0.1, keine Abhängigkeiten außer Python 3 und `godot` im PATH
(oder Umgebungsvariable GODOT).
"""
import argparse
import http.server
import json
import gebaeude_api
import os
import subprocess
from pathlib import Path

HIER = Path(__file__).resolve().parent
PROJEKT = HIER.parent.parent
NETZ = HIER / "data" / "netz.json"
OVERRIDES = PROJEKT / "resources" / "city" / "street_plan.overrides.json"
EXPORT = "res://tools/dev/street_editor_export.gd"
WELT = "res://src/world/world.tscn"
_spiel: "subprocess.Popen | None" = None


def spielen() -> None:
    """Startet Godot direkt in der Stadt; läuft es schon, lädt es die Straßen live neu."""
    global _spiel
    if _spiel is not None and _spiel.poll() is None:
        return
    godot = os.environ.get("GODOT", "godot")
    _spiel = subprocess.Popen([godot, "--path", str(PROJEKT), WELT])
MAX_BYTES = 20 * 1024 * 1024


def exportieren() -> str:
    """Startet den headless Export; Rückgabe: Godot-Ausgabe."""
    godot = os.environ.get("GODOT", "godot")
    lauf = subprocess.run(
        [godot, "--headless", "--path", str(PROJEKT), "-s", EXPORT],
        capture_output=True, text=True, timeout=600,
    )
    if lauf.returncode != 0 or not NETZ.exists():
        raise RuntimeError(lauf.stdout[-4000:] + lauf.stderr[-4000:])
    return lauf.stdout


def pruefe_overrides(doc: object) -> None:
    """Grobe Formprüfung, bevor die Datei im Projekt landet."""
    if not isinstance(doc, dict) or not isinstance(doc.get("ops"), list):
        raise ValueError("erwartet {\"version\": 1, \"ops\": [...]}")
    for op in doc["ops"]:
        if not isinstance(op, dict) or op.get("op") not in ("add", "remove", "move", "roundabout"):
            raise ValueError(f"ungültige Operation: {op!r}"[:200])


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(HIER), **kwargs)

    def end_headers(self) -> None:
        # Editor-Dateien nie zwischenspeichern, sonst lädt der Browser alte Skripte.
        if not self.path.startswith("/api/"):
            self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def _antwort(self, code: int, body: bytes, typ: str = "application/json") -> None:
        self.send_response(code)
        self.send_header("Content-Type", typ)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _fehler(self, code: int, text: str) -> None:
        self._antwort(code, text.encode("utf-8"), "text/plain; charset=utf-8")

    def do_GET(self) -> None:
        if gebaeude_api.behandle(self, "GET"): return
        welt = {"/api/welt": "world_map.json", "/api/hoehe": "heightmap.f32"}.get(self.path.split("?")[0])
        if welt:
            datei = PROJEKT / "resources" / "world" / welt
            typ = "application/json" if welt.endswith(".json") else "application/octet-stream"
            self._antwort(200, datei.read_bytes(), typ)
            return
        if self.path.split("?")[0] != "/api/netz":
            super().do_GET()
            return
        try:
            if not NETZ.exists():
                exportieren()
            self._antwort(200, NETZ.read_bytes())
        except Exception as e:  # noqa: BLE001 – Fehler an den Editor melden
            self._fehler(500, f"Export fehlgeschlagen:\n{e}")

    def do_POST(self) -> None:
        if gebaeude_api.behandle(self, "POST"): return
        pfad = self.path.split("?")[0]
        try:
            if pfad == "/api/overrides":
                laenge = int(self.headers.get("Content-Length", "0"))
                if laenge > MAX_BYTES:
                    raise ValueError("zu groß")
                doc = json.loads(self.rfile.read(laenge))
                pruefe_overrides(doc)
                OVERRIDES.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", "utf-8")
                self._antwort(200, b'{"ok": true}')
            elif pfad == "/api/spielen":
                spielen()
                self._antwort(200, b'{"ok": true}')
            elif pfad == "/api/pruefen":
                print(exportieren())
                self._antwort(200, NETZ.read_bytes())
            else:
                self._fehler(404, "unbekannt")
        except ValueError as e:
            self._fehler(400, str(e))
        except Exception as e:  # noqa: BLE001
            self._fehler(500, str(e))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--port", type=int, default=8770)
    args = ap.parse_args()
    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"Straßeneditor: http://127.0.0.1:{args.port}  (Strg+C beendet)")
    server.serve_forever()


if __name__ == "__main__":
    main()
