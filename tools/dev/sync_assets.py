#!/usr/bin/env python3
"""Sync der eigenen Blender-GLBs in das Spiel-Repo (A0.2).

--add <package> <file...>  kopiert <source>/<package>/export/einzeln/<file>
                           nach assets/models/<gruppe>/ und trägt sha256 in
                           assets/models/manifest.json ein. Ein <file> mit "/"
                           ist ein Pfad im Paket (z. B. godot/atlas.png);
                           --dest <ordner> (relativ zum Repo) ändert das Ziel.
--check                    vergleicht sha256 aller Manifest-Einträge mit der
                           Quelle; exit 1 bei "veraltet:"/"fehlt:", sonst 0
                           (bei fehlender Quelle: 0 mit Hinweis).
Nur dieses Skript schreibt das Manifest. GLBs werden nie im Repo bearbeitet.
"""

import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
DEFAULT_SOURCE = Path.home() / "Projekte" / "Blender" / "assets"
MANIFEST = REPO / "assets" / "models" / "manifest.json"
MODELS = REPO / "assets" / "models"

# Paket -> Zielfgruppe (aus den READMEs der Blender-Pakete, Abschnitt 3).
PACKAGE_GROUPS = {
    "neonpixel-altstadt": "altstadt",
    "neonpixel-bahnhofsviertel": "bahnhofsviertel",
    "neonpixel-baeume": "baeume",
    "neonpixel-dachbausatz": "dachbausatz",
    "neonpixel-hinterhoefe": "hinterhoefe",
    "neonpixel-kulturmeile": "kulturmeile",
    "neonpixel-oeffentlich": "oeffentlich",
    "neonpixel-plaetze": "plaetze",
    "neonpixel-werkviertel": "werkviertel",
    "neonpixel-slums": "slums",
    "neonpixel-industrie": "industrie",
    "neonpixel-wolkenkratzer": "wolkenkratzer",
    "neonpixel-blumen": "blumen",
    "neonpixel-broadway-inseln": "broadway",
    "neonpixel-buesche": "buesche",
    "neonpixel-fahrzeuge": "fahrzeuge",
    "neonpixel-gastro": "innen/gastro",
    "neonpixel-justiz": "innen/justiz",
    "neonpixel-moebel": "innen/moebel",
    "neonpixel-wohnen": "innen/wohnen",
    "neonpixel-gras": "gras",
    "neonpixel-haeuser": "haeuser",
    "neonpixel-hochhaeuser": "hochhaeuser",
    "neonpixel-kleinkram": "kleinkram",
    "neonpixel-menschen": "menschen",
    "neonpixel-neonschilder": "schilder",
    "neonpixel-park": "park",
    "neonpixel-stadtbauten": "stadtbauten",
    "neonpixel-strassen": "strasse",
    "neonpixel-strassenmoebel": "strasse",
    "neonpixel-tiere": "tiere",
    "neonpixel-wahrzeichen": "wahrzeichen",
    "neonpixel-zaeune": "garten",
    "neonpixel-zweiraeder": "zweiraeder",
    # Städte (resources/staedte/<stadt>.json ordnet die Gruppen einer Stadt zu)
    "bonn-wahrzeichen": "bonn_wahrzeichen",
    "bonn-kirchen": "bonn_kirchen",
    "bonn-villa": "bonn_villen",
    "bonn-kleinbau": "bonn_kleinbau",
}


def sha256_of(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_manifest() -> dict:
    if MANIFEST.exists():
        return json.loads(MANIFEST.read_text(encoding="utf-8"))
    return {"files": {}}


def save_manifest(manifest: dict) -> None:
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST.write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )


def source_path(source: Path, package: str, file: str) -> Path:
    """Ohne "/" liegt die Datei in export/einzeln/, sonst direkt im Paket."""
    inner = file if "/" in file else f"export/einzeln/{file}"
    return source / package / inner


def cmd_add(
    package: str, files: list[str], source: Path, group: str | None, dest: str | None
) -> int:
    if not source.is_dir():
        print(f"Quelle nicht gefunden: {source}")
        return 1
    resolved_group = group or PACKAGE_GROUPS.get(package)
    if resolved_group is None:
        print(f"Unbekanntes Paket ohne --group: {package}")
        return 1
    manifest = load_manifest()
    target_dir = REPO / dest if dest else MODELS / resolved_group
    target_dir.mkdir(parents=True, exist_ok=True)
    for name in files:
        src = source_path(source, package, name)
        if not src.is_file():
            print(f"fehlt in der Quelle: {src}")
            return 1
        dst = target_dir / Path(name).name
        shutil.copy2(src, dst)
        entry = {
            "group": resolved_group,
            "file": name,
            "source_package": package,
            "sha256": sha256_of(src),
        }
        if dest:
            entry["target"] = f"{dest.rstrip('/')}/{dst.name}"
        manifest["files"][f"{resolved_group}/{dst.name}"] = entry
        print(f"hinzugefügt: {resolved_group}/{name} (sha256 {sha256_of(src)[:12]}…)")
    save_manifest(manifest)
    return 0


def cmd_check(source: Path) -> int:
    if not source.is_dir():
        print("Quelle nicht gefunden:", source)
        return 0
    manifest = load_manifest()
    problems = 0
    for key, entry in sorted(manifest.get("files", {}).items()):
        src = source_path(source, entry["source_package"], entry["file"])
        if not src.is_file():
            print(f"fehlt: {key} (Quelle {src})")
            problems += 1
            continue
        digest = sha256_of(src)
        if digest != entry["sha256"]:
            print(f"veraltet: {key} (Manifest {entry['sha256'][:12]}…, Quelle {digest[:12]}…)")
            problems += 1
        local = REPO / entry["target"] if "target" in entry else MODELS / key
        if not local.is_file():
            print(f"fehlt lokal: {key}")
            problems += 1
    if problems:
        print(f"{problems} Problem(e).")
        return 1
    print(f"alle {len(manifest.get('files', {}))} Manifest-Einträge ok.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    args, rest = parser.parse_known_args()
    if rest and rest[0] == "--add":
        add_parser = argparse.ArgumentParser()
        add_parser.add_argument("package")
        add_parser.add_argument("files", nargs="+")
        add_parser.add_argument("--group", default=None)
        add_parser.add_argument("--dest", default=None)
        add = add_parser.parse_args(rest[1:])
        return cmd_add(add.package, add.files, args.source, add.group, add.dest)
    if rest and rest[0] == "--check":
        return cmd_check(args.source)
    parser.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
