"""API für den Gebäude-Editor (Godot-headless-Server + Thumbnails).

Wird von serve.py eingebunden: gebaeude_api.behandle(handler, methode).
"""
import json
import os
import re
import subprocess
import threading
import time
from pathlib import Path

HIER = Path(__file__).resolve().parent
PROJEKT = HIER.parent.parent
THUMBS = PROJEKT / "assets" / "textures" / "building_thumbs"
MAX_BYTES = 20 * 1024 * 1024

_prozess: "subprocess.Popen | None" = None
_sperre = threading.Lock()
_id_zaehler = 0


def _neue_id() -> int:
    global _id_zaehler
    _id_zaehler += 1
    return _id_zaehler


def _starte() -> None:
    global _prozess
    godot = os.environ.get("GODOT", "godot")
    _prozess = subprocess.Popen(
        [godot, "--headless", "--path", str(PROJEKT), "-s", "res://tools/dev/building_server.gd"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        bufsize=1,
    )
    frist = time.time() + 120
    try:
        while time.time() < frist:
            zeile = _prozess.stdout.readline()
            if zeile == "":
                if _prozess.poll() is not None:
                    raise RuntimeError(f"Godot-Prozess beendet (Code {_prozess.returncode})")
                continue
            zeile = zeile.strip()
            if not zeile.startswith("{"):
                continue
            try:
                obj = json.loads(zeile)
            except json.JSONDecodeError:
                continue
            if obj.get("bereit") is True:
                return
        raise TimeoutError("Timeout beim Warten auf Godot-Bereitschaft")
    except Exception:
        try:
            if _prozess is not None:
                _prozess.kill()
        except Exception:  # noqa: BLE001
            pass
        _prozess = None
        raise


def _sicherstellen() -> None:
    global _prozess
    if _prozess is not None and _prozess.poll() is None:
        return
    if _prozess is not None:
        try:
            _prozess.kill()
        except Exception:  # noqa: BLE001
            pass
        _prozess = None
    _starte()


def _anfrage(befehl: str, params: dict | None = None) -> dict:
    global _prozess
    with _sperre:
        for versuch in range(2):
            try:
                _sicherstellen()
                assert _prozess is not None
                anfrage = {"id": _neue_id(), "cmd": befehl}
                if params:
                    for schluessel, wert in params.items():
                        anfrage[schluessel] = wert
                _prozess.stdin.write(json.dumps(anfrage, ensure_ascii=False) + "\n")
                _prozess.stdin.flush()
                while True:
                    zeile = _prozess.stdout.readline()
                    if zeile == "":
                        if _prozess.poll() is not None:
                            raise RuntimeError(f"Godot-Prozess beendet (Code {_prozess.returncode})")
                        continue
                    zeile = zeile.strip()
                    if not zeile.startswith("{"):
                        continue
                    try:
                        obj = json.loads(zeile)
                    except json.JSONDecodeError:
                        continue
                    if obj.get("id") == anfrage["id"]:
                        return obj
            except Exception:  # noqa: BLE001
                try:
                    if _prozess is not None:
                        _prozess.kill()
                except Exception:  # noqa: BLE001
                    pass
                _prozess = None
                if versuch == 1:
                    raise
    raise RuntimeError("Anfrage fehlgeschlagen")


def behandle(handler, methode: str) -> bool:
    pfad = handler.path.split("?")[0]
    if not pfad.startswith("/api/gebaeude"):
        return False

    if pfad == "/api/gebaeude":
        if methode != "GET":
            handler._fehler(405, "Methode nicht erlaubt")
            return True
        try:
            katalog_antwort = _anfrage("katalog")
            eintraege_antwort = _anfrage("laden")
            ergebnis = {
                "katalog": katalog_antwort.get("katalog"),
                "kategorien": katalog_antwort.get("kategorien", {}),
                "namen": katalog_antwort.get("namen", {}),
                "gebiete": katalog_antwort.get("gebiete", {}),
                "kategorie_liste": katalog_antwort.get("kategorie_liste", []),
                "eintraege": eintraege_antwort.get("eintraege"),
                "entfernt": eintraege_antwort.get("entfernt", []),
            }
            handler._antwort(200, json.dumps(ergebnis, ensure_ascii=False).encode("utf-8"), "application/json")
        except Exception as e:  # noqa: BLE001
            handler._fehler(500, str(e))
        return True

    if pfad.startswith("/api/gebaeude/bild/"):
        if methode != "GET":
            handler._fehler(405, "Methode nicht erlaubt")
            return True
        dateiname = pfad[len("/api/gebaeude/bild/"):]
        if not dateiname.endswith(".png"):
            handler._fehler(404, "nicht gefunden")
            return True
        name = dateiname[:-4]
        if re.fullmatch(r"[A-Za-z0-9_]+", name) is None:
            handler._fehler(404, "nicht gefunden")
            return True
        datei = THUMBS / (name + ".png")
        if not datei.is_file():
            handler._fehler(404, "nicht gefunden")
            return True
        try:
            handler._antwort(200, datei.read_bytes(), "image/png")
        except Exception as e:  # noqa: BLE001
            handler._fehler(500, str(e))
        return True

    if pfad in ("/api/gebaeude/einrasten", "/api/gebaeude/auffuellen", "/api/gebaeude/speichern", "/api/gebaeude/grundriss", "/api/gebaeude/bestand"):
        if methode != "POST":
            handler._fehler(405, "Methode nicht erlaubt")
            return True
        try:
            laenge = int(handler.headers.get("Content-Length", "0"))
        except ValueError:
            handler._fehler(400, "ungültige Länge")
            return True
        if laenge > MAX_BYTES:
            handler._fehler(400, "zu groß")
            return True
        try:
            roh = handler.rfile.read(laenge) if laenge > 0 else b""
            body = json.loads(roh.decode("utf-8")) if roh else {}
        except (json.JSONDecodeError, UnicodeDecodeError) as e:
            handler._fehler(400, f"ungültiges JSON: {e}")
            return True
        if not isinstance(body, dict):
            handler._fehler(400, "JSON-Objekt erwartet")
            return True
        befehl = pfad.rsplit("/", 1)[-1]
        try:
            antwort = _anfrage(befehl, body)
        except Exception as e:  # noqa: BLE001
            handler._fehler(500, str(e))
            return True
        antwort.pop("id", None)
        handler._antwort(200, json.dumps(antwort, ensure_ascii=False).encode("utf-8"), "application/json")
        return True

    handler._fehler(404, "unbekannt")
    return True
