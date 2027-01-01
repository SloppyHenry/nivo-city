#!/usr/bin/env python3
"""Sync the project's own Blender GLBs into the game repo.

--add <package> <file...>  copies <source>/<package>/export/einzeln/<file>
                           to assets/models/<group>/ and records its sha256 in
                           assets/models/manifest.json. A <file> containing "/"
                           is a path inside the package (e.g. godot/atlas.png);
                           --dest <folder> (relative to the repo) changes the target.
--check                    compares the sha256 of all manifest entries with the
                           source; exit 1 on "outdated:"/"missing:", otherwise 0
                           (0 with a note if the source is missing).
Source folder: --source <folder>, otherwise the environment variable
NIVO_ASSET_SOURCE, otherwise ./asset-source.
Only this script writes the manifest. GLBs are never edited in the repo.
"""

import argparse
import hashlib
import json
import os
import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
DEFAULT_SOURCE = Path(os.environ.get("NIVO_ASSET_SOURCE", "asset-source"))
MANIFEST = REPO / "assets" / "models" / "manifest.json"
MODELS = REPO / "assets" / "models"

# Package -> target group (from the READMEs of the Blender packages).
PACKAGE_GROUPS = {
    "nivocity-kino": "freizeit",
    "nivocity-ortsbau-cozy": "ortsbau",
    "neonpixel-altstadt": "altstadt",
    "neonpixel-altstadt-wohnen": "altstadt",
    "neonpixel-bahnhofsviertel-wohnen": "bahnhofsviertel",
    "neonpixel-chinatown-wohnen": "chinatown",
    "neonpixel-haeuser-wohnen": "haeuser",
    "neonpixel-hochhaeuser-wohnen": "hochhaeuser",
    "neonpixel-koreatown-wohnen": "koreatown",
    "neonpixel-kulturmeile-wohnen": "kulturmeile",
    "neonpixel-little-italy-wohnen": "little_italy",
    "neonpixel-stadtbauten-wohnen": "stadtbauten",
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
    "neonpixel-busse": "busse",
    "neonpixel-fahrzeuge": "fahrzeuge",
    "neonpixel-gastro": "innen/gastro",
    "neonpixel-justiz": "innen/justiz",
    "neonpixel-moebel": "innen/moebel",
    "neonpixel-wohnungsmoebel": "innen/wohnungsmoebel",
    "neonpixel-haushalt": "innen/haushalt",
    "neonpixel-objektmoebel": "innen/wohnungsmoebel",
    "neonpixel-einsatz-interieur-weich": "innen/wohnungsmoebel",
    "neonpixel-nachtleben-moebel": "innen/nachtleben",
    "nivocity-kinomoebel": "innen/kino",
    "neonpixel-leuchten": "innen/leuchten",
    "neonpixel-arena-moebel": "innen/arena",
    "nivocity-flughafenmoebel": "innen/flughafen",
    "nivocity-kraftwerkmoebel": "innen/kraftwerk",
    "nivocity-gewerbemoebel": "innen/gewerbe",
    "neonpixel-laden-props": "innen/laden",
    "neonpixel-ladenmoebel": "innen/laden",
    "neonpixel-bowlingbahn": "innen/bowling",
    "neonpixel-requisiten": "innen/requisiten",
    "neonpixel-technik": "innen/technik",
    "neonpixel-waren": "innen/waren",
    "neonpixel-spielgeraete": "innen/spielgeraete",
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
    "neonpixel-laternen": "strasse",
    "neonpixel-tiere": "tiere",
    "neonpixel-wahrzeichen": "wahrzeichen",
    "nivocity-sternwarte-blender": "wahrzeichen",
    "neonpixel-zaeune": "garten",
    "neonpixel-zweiraeder": "zweiraeder",
    # Cities (resources/staedte/<city>.json assigns the groups to a city)
    "bonn-wahrzeichen": "bonn_wahrzeichen",
    "bonn-kirchen": "bonn_kirchen",
    "bonn-villa": "bonn_villen",
    "bonn-kleinbau": "bonn_kleinbau",
    "bonn-wahrzeichen2": "bonn_wahrzeichen2",
    "bonn-wahrzeichen-p2": "bonn_wahrzeichen_p2",
    # Cologne: churches go to koeln_kirchen with --group, the rest here.
    "cologne-wahrzeichen": "koeln_wahrzeichen",
    "neonpixel-villen": "villen",
    "neonpixel-chinatown": "chinatown",
    "neonpixel-koreatown": "koreatown",
    "neonpixel-little-italy": "little_italy",
    "neonpixel-laeden": "laeden",
    "neonpixel-aemter": "aemter",
    "neonpixel-campus": "campus",
    "neonpixel-vergnuegen": "vergnuegen",
    "neonpixel-unterwelt": "unterwelt",
    "neonpixel-freizeit": "freizeit",
    "neonpixel-nachtleben": "nachtleben",
    "neonpixel-partyschiff": "partyschiff",
    "nachtclips": "nivopixelv2/clips",
    "neonpixel-bowlingcenter-cozy": "freizeit",
    "neonpixel-arbeit": "arbeit",
    "neonpixel-weltwahrzeichen": "weltwahrzeichen",
    "neonpixel-hafen": "hafen",
    "neonpixel-bruecke": "bruecke",
    "nivocity-wachen": "wachen",
    "nivocity-wachen-spezial": "wachen",
    "nivocity-hafenbauten": "hafen",
    # The car park of the airport goes to parken (--group)
    "nivocity-flughafen": "flughafen",
    "nivocity-kraftwerk-cozy": "kraftwerk",
    "nivocity-kraftwerk-rund": "ruine",
    # Rides; a plaza is joined to its ride by tools/dev/rides/join_plaza.py
    "nivocity-mondrad": "fahrgeschaefte",
    # Building site, set in the map editor
    "neonpixel-baustelle-cozy": "baustelle",
    # Subway kit (stations, stairs, tunnels) and train
    "neonpixel-ubahn-v3": "ubahn",
    "neonpixel-ubahn-zugaenge-v3": "ubahn",
    "neonpixel-ubahn-tunnel-v3": "ubahn",
    "neonpixel-ubahnzug-v3": "ubahn",
    "nivocity-ubahn-saeule": "ubahn",
    # Footbridge and railing of the canal; the bridge goes to hafen (--group)
    "nivocity-kanalteile": "props",
    "nivocity-kanalgelaender-neon": "props",
    "nivocity-bildschirme": "bildschirme",
    # Car parks, garages and the truck yard, drivable (docs/concepts/PARKING.md)
    "nivocity-parken": "parken",
    "nivocity-props-park": "props",
    "nivocity-props-strasse": "props",
    "nivocity-props-parken": "props",
    "nivocity-props-wasser": "props",
    "nivocity-props-stadtrand": "props",
    "nivocity-props-steine": "props",
    "nivocity-props-hecken": "pflanzen",
    "nivocity-props-vegetation": "pflanzen",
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
    """Without "/" the file lives in export/einzeln/, otherwise directly in the package."""
    inner = file if "/" in file else f"export/einzeln/{file}"
    direct = source / package
    if not direct.is_dir():
        # Packages may sit in category folders (e.g. fahrzeuge/autos/<package>).
        # Copies of a package without the exported file do not count.
        found = sorted(p for p in source.rglob(package) if (p / "projekt.json").is_file())
        found = [p for p in found if (p / inner).is_file()] or found
        if found:
            direct = found[0]
    return direct / inner


def cmd_add(
    package: str, files: list[str], source: Path, group: str | None, dest: str | None
) -> int:
    if not source.is_dir():
        print(f"Source not found: {source}")
        return 1
    resolved_group = group or PACKAGE_GROUPS.get(package)
    if resolved_group is None:
        print(f"Unknown package without --group: {package}")
        return 1
    manifest = load_manifest()
    target_dir = REPO / dest if dest else MODELS / resolved_group
    target_dir.mkdir(parents=True, exist_ok=True)
    for name in files:
        src = source_path(source, package, name)
        if not src.is_file():
            print(f"missing in the source: {src}")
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
        print(f"added: {resolved_group}/{name} (sha256 {sha256_of(src)[:12]}…)")
    save_manifest(manifest)
    return 0


def cmd_check(source: Path) -> int:
    if not source.is_dir():
        print("Source not found:", source)
        return 0
    manifest = load_manifest()
    problems = 0
    for key, entry in sorted(manifest.get("files", {}).items()):
        src = source_path(source, entry["source_package"], entry["file"])
        if not src.is_file():
            print(f"missing: {key} (source {src})")
            problems += 1
            continue
        digest = sha256_of(src)
        if digest != entry["sha256"]:
            print(f"outdated: {key} (manifest {entry['sha256'][:12]}…, source {digest[:12]}…)")
            problems += 1
        local = REPO / entry["target"] if "target" in entry else MODELS / key
        if not local.is_file():
            print(f"missing locally: {key}")
            problems += 1
    if problems:
        print(f"{problems} problem(s).")
        return 1
    print(f"all {len(manifest.get('files', {}))} manifest entries ok.")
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
