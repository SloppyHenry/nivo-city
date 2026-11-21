#!/usr/bin/env python3
"""Lokaler Server für den Straßeneditor (docs/STRASSENEDITOR.md).

    python3 tools/strassen_editor/serve.py [--port 8765]

GET  /               Editor (Dateien aus diesem Ordner)
GET  /api/netz       data/netz.json (fehlt sie, wird zuerst exportiert)
POST /api/overrides  schreibt resources/city/street_plan.overrides.json
POST /api/pruefen    Godot-Export + Regelprüfung, Antwort: neue netz.json
/api/gebaeude*  Gebäude-Editor (gebaeude_api.py)
/api/netz/original  generierter Plan ohne Overrides (original_api.py)
/api/versionen*  Versionen aller Editor-Dateien (versionen_api.py)
/api/daten/<viertel|props|spots>  kleine JSON-Dateien neben dem Plan (daten_api.py)
GET  /api/bepflanzung                 Bepflanzungs-Datei + Katalog
GET  /api/bepflanzung/grundrisse      Gebäude-Grundrisse
POST /api/bepflanzung                 speichert street_plan.greenery.json
POST /api/bepflanzung/generieren      generiert Objekte je Fläche
POST /api/bepflanzung/frei            Freiprüfung von Punkten
GET  /api/vorschaubild/<g>__<n>.png   Vorschaubild aus assets/textures/greenery_thumbs/

Nur 127.0.0.1, keine Abhängigkeiten außer Python 3 und `godot` im PATH
(oder Umgebungsvariable GODOT).
"""
import argparse
import http.server
import json
import daten_api
import gebaeude_api
import original_api
import versionen_api
import os
import re
import subprocess
import threading
from pathlib import Path

HIER = Path(__file__).resolve().parent
PROJEKT = HIER.parent.parent
NETZ = HIER / "data" / "netz.json"
OVERRIDES = PROJEKT / "resources" / "city" / "street_plan.overrides.json"
EXPORT = "res://tools/dev/street_editor_export.gd"
WELT = "res://src/world/world.tscn"
_spiel: "subprocess.Popen | None" = None
_greenery: "subprocess.Popen | None" = None
_greenery_lock = threading.Lock()
GREENERY = PROJEKT / "resources" / "city" / "street_plan.greenery.json"
GREENERY_SCRIPT = "res://tools/dev/greenery_server.gd"
GREENERY_THUMBS = PROJEKT / "assets" / "textures" / "greenery_thumbs"


def _greenery_start() -> None:
    global _greenery
    if _greenery is not None and _greenery.poll() is None:
        return
    godot = os.environ.get("GODOT", "godot")
    _greenery = subprocess.Popen(
        [godot, "--headless", "--path", str(PROJEKT), "-s", GREENERY_SCRIPT],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        text=True, bufsize=1, cwd=str(PROJEKT),
    )


def greenery_anfrage(req: dict) -> dict:
    global _greenery
    for _ in range(2):
        with _greenery_lock:
            if _greenery is None or _greenery.poll() is not None:
                _greenery = None
                _greenery_start()
            proc = _greenery
            try:
                proc.stdin.write(json.dumps(req) + "\n")
                proc.stdin.flush()
            except (BrokenPipeError, OSError):
                try:
                    proc.kill()
                except Exception:  # noqa: BLE001
                    pass
                _greenery = None
                continue
            antwort = None
            while True:
                zeile = proc.stdout.readline()
                if not zeile:
                    break
                zeile = zeile.strip()
                if zeile.startswith("@@"):
                    try:
                        antwort = json.loads(zeile[2:])
                    except json.JSONDecodeError:
                        antwort = {"error": "ungültiges JSON von Godot"}
                    break
            if antwort is None:
                try:
                    proc.kill()
                except Exception:  # noqa: BLE001
                    pass
                _greenery = None
                continue
            return antwort
    raise RuntimeError("Godot-Bepflanzungsserver nicht erreichbar")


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


def pruefe_greenery(doc: object) -> None:
    """Grobe Formprüfung der Bepflanzungs-Datei."""
    if not isinstance(doc, dict):
        raise ValueError("erwartet ein Objekt")
    if not isinstance(doc.get("areas"), list) or not isinstance(doc.get("objects"), list):
        raise ValueError("erwartet areas und objects als Listen")
    for flaeche in doc["areas"]:
        if not isinstance(flaeche, dict) or not isinstance(flaeche.get("points"), list):
            raise ValueError("Fläche ohne points-Liste")
        if len(flaeche["points"]) < 2:
            raise ValueError("points braucht mindestens 2 Punkte")
    for obj in doc["objects"]:
        if not isinstance(obj, dict) or not isinstance(obj.get("key"), str):
            raise ValueError("Objekt ohne str key")
        for koord in ("x", "z"):
            wert = obj.get(koord)
            if isinstance(wert, bool) or not isinstance(wert, (int, float)):
                raise ValueError(f"Objekt: {koord} muss eine Zahl sein")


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
        if gebaeude_api.behandle(self, "GET") or original_api.behandle(self, "GET") or daten_api.behandle(self, "GET") or versionen_api.behandle(self, "GET"): return
        welt = {"/api/welt": "world_map.json", "/api/hoehe": "heightmap.f32"}.get(self.path.split("?")[0])
        if welt:
            datei = PROJEKT / "resources" / "world" / welt
            typ = "application/json" if welt.endswith(".json") else "application/octet-stream"
            self._antwort(200, datei.read_bytes(), typ)
            return
        pfad = self.path.split("?")[0]
        if pfad == "/api/bepflanzung":
            try:
                if GREENERY.exists():
                    try:
                        datei = json.loads(GREENERY.read_text("utf-8"))
                    except (json.JSONDecodeError, OSError):
                        datei = {"version": 1, "areas": [], "objects": []}
                else:
                    datei = {"version": 1, "areas": [], "objects": []}
                katalog = greenery_anfrage({"cmd": "katalog"})
                self._antwort(200, json.dumps({"datei": datei, "katalog": katalog}, ensure_ascii=False).encode("utf-8"))
            except Exception as e:  # noqa: BLE001
                self._fehler(500, str(e))
            return
        if pfad == "/api/bepflanzung/grundrisse":
            try:
                antwort = greenery_anfrage({"cmd": "grundrisse"})
                self._antwort(200, json.dumps(antwort, ensure_ascii=False).encode("utf-8"))
            except Exception as e:  # noqa: BLE001
                self._fehler(500, str(e))
            return
        m = re.fullmatch(r"/api/vorschaubild/([a-z0-9_]+)__([a-z0-9_]+)\.png", pfad)
        if m:
            datei = GREENERY_THUMBS / f"{m.group(1)}__{m.group(2)}.png"
            if datei.is_file():
                self._antwort(200, datei.read_bytes(), "image/png")
            else:
                self._fehler(404, "nicht gefunden")
            return
        if pfad != "/api/netz":
            super().do_GET()
            return
        try:
            if not NETZ.exists():
                exportieren()
            self._antwort(200, NETZ.read_bytes())
        except Exception as e:  # noqa: BLE001 – Fehler an den Editor melden
            self._fehler(500, f"Export fehlgeschlagen:\n{e}")

    def do_POST(self) -> None:
        if gebaeude_api.behandle(self, "POST") or daten_api.behandle(self, "POST") or versionen_api.behandle(self, "POST"): return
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
            elif pfad == "/api/bepflanzung":
                laenge = int(self.headers.get("Content-Length", "0"))
                if laenge > MAX_BYTES:
                    raise ValueError("zu groß")
                doc = json.loads(self.rfile.read(laenge))
                pruefe_greenery(doc)
                GREENERY.write_text(json.dumps(doc, indent="\t", ensure_ascii=False), encoding="utf-8")
                self._antwort(200, b'{"ok": true}')
            elif pfad == "/api/bepflanzung/generieren":
                laenge = int(self.headers.get("Content-Length", "0"))
                if laenge > MAX_BYTES:
                    raise ValueError("zu groß")
                body = json.loads(self.rfile.read(laenge))
                antwort = greenery_anfrage({"cmd": "generieren", "areas": body.get("areas", [])})
                self._antwort(200, json.dumps(antwort, ensure_ascii=False).encode("utf-8"))
            elif pfad == "/api/bepflanzung/frei":
                laenge = int(self.headers.get("Content-Length", "0"))
                if laenge > MAX_BYTES:
                    raise ValueError("zu groß")
                body = json.loads(self.rfile.read(laenge))
                antwort = greenery_anfrage({"cmd": "frei", "points": body.get("points", [])})
                self._antwort(200, json.dumps(antwort, ensure_ascii=False).encode("utf-8"))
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
