# Straßeneditor (Phase 1: Grundgerüst)

> **Archiviert (B8, 2026-11-26).** Gebaut wird im Bau-Modus im Spiel (`docs/konzepte/WELTEDITOR_KONZEPT.md`,
> Zuordnung aller Funktionen in `docs/B8_INVENTUR.md`). Pfade unten sind der alte Stand. Das
> Override-Format gilt noch für den alten Ladepfad (`StreetOverrides`, `MapSource.enabled = false`).

Ziel: Straßen von Hand einzeichnen, löschen und verschieben, ohne die Plan-Vorlage
(`tools/dev/karten/strassennetz_vorlage.py`) anzufassen. Der Generator bleibt Quelle des Netzes;
die Handarbeit liegt als **Override-Liste** daneben und hat Vorrang.

## Ablauf

```
resources/city/street_plan.json            (generiert, unverändert)
resources/city/street_plan.overrides.json  (Handarbeit aus dem Editor)
        │
        ▼  StreetPlanData.load_file()  ── wendet die Overrides an (StreetOverrides)
StreetPlan (Polylinien) ──▶ StreetGraph.build() ──▶ Normalizer/Kurven ──▶ Meshes ──▶ StreetChecker
        │
        ▼  tools/dev/street_editor_export.gd (headless)
tools/strassen_editor/data/netz.json       (Graph, Plan-Ebenen, Regeln, Verstöße, Override-Protokoll)
        │
        ▼  tools/strassen_editor/index.html (über serve.py)
Editor: neue Operationen anhängen ──▶ speichern (overrides.json) ──▶ „Prüfen" exportiert neu
```

**Einhängepunkt:** nur `StreetPlanData.load_file()`. Gibt es neben dem Plan eine Datei
`<plan>.overrides.json`, werden ihre Operationen auf `plan.roads` angewendet, **bevor** der Graph
gebaut wird. Damit laufen alle Regeln (Einrasten, Stümpfe, Knick, Kurvenrundung,
Kreuzungsmodell) und die Prüfung unverändert auch über die Handarbeit. Testpläne haben keine
Override-Datei und bleiben unberührt.

Warum Plan-Ebene statt Graph-Ebene: Knoten- und Kantenindizes ändern sich bei jeder Generierung
und jedem Normalizer-Schritt. Operationen sind deshalb **geometrisch** (Koordinaten in Metern) und
überleben eine Neugenerierung, solange die Straße ungefähr dort bleibt.

## Override-Format (`street_plan.overrides.json`)

```json
{
  "version": 1,
  "ops": [
    {"op": "remove", "class": "GRID", "points": [[x, z], ...]},
    {"op": "move", "from": [x, z], "to": [x, z]},
    {"op": "add", "class": "COLLECTOR", "name": "Neue Straße", "points": [[x, z], ...]}
  ]
}
```

Jede Operation kann `"kind"` tragen: `strasse` (Standard), `gleis` (wirkt auf `plan.tracks`, ohne
`class`) oder `parkweg` (Klassen FOOTPATH/GRAVEL/FOREST, Standard FOOTPATH). Weitere Felder:

| Feld | Bedeutung | Generator |
|---|---|---|
| `type` | Straßentyp: `autobahn` (HIGHWAY), `stadt_einspurig` (GRID/COLLECTOR/LANE), `stadt_mehrspurig` (MAIN/BOULEVARD, 2 Spuren je Richtung), `auffahrt` (RAMP), `einbahn` | Klassen ja; Typ selbst nur Information |
| `oneway` | `forward` = Zeichenrichtung, `backward` = entgegen | nein, vorgemerkt |
| `tunnel`, `crossings` | Gleis: Tunnel, Bahnübergänge | nein, vorgemerkt |
| `{"op": "roundabout", "center": [x, z], "radius": r, "class": ...}` | Kreisel als eigenes Element | nein, vorgemerkt |

Autobahn: kein Gehweg und keine Zebrastreifen hat HIGHWAY schon (Gehweg 0); „nur an Auffahrten
anbindbar“ prüft noch niemand. Gleise: Vorrang vor Straßen und Häusern, Schotterbett, Zäune sind
vorgemerkt; Mindestradius 150 m nur als Editor-Vorschau (`StreetEditorTypes`). Die Tabellen `kinds`
und `street_types` stehen auch in `netz.json`.

Die Liste wird **der Reihe nach** angewendet (Rückgängig = letzte Operation entfernen).

| op | Wirkung im Plan | Toleranz |
|---|---|---|
| `remove` | Schneidet aus allen Plan-Straßen der Klasse den Abschnitt heraus, der parallel und innerhalb `REMOVE_TOL` an der angegebenen Kanten-Polylinie liegt, genau zwischen deren Endpunkten. Reste enden an den Kreuzungen. | 6 m, parallel ≥ 0,85 |
| `move` | Alle Plan-Punkte innerhalb `MOVE_TOL` um `from` springen auf `to`; läuft eine Straße nur durch, wird dort ein Punkt eingefügt. | 3 m |
| `add` | Neue Plan-Straße. Punkte sind bereits im Editor geglättet (Kurven mit Mindestradius der Klasse). Fehlt `y`, kommt es aus `GroundHeight`. | – |

Trifft eine Operation nichts, steht eine Warnung im Protokoll (`netz.json` → `override_log`).

## Editor (`tools/strassen_editor/`)

Ohne Build-Tools: `index.html`, `editor.js` (Zustand, Laden/Speichern, Zeichnen), `werkzeuge.js`
(Maus/Tastatur, Einrasten), `seite.js` (Seitenleiste), `karte.js` (Ansicht, Zeichenhilfen),
`kurven.js` (Glättung, Editor-Regeln), `serve.py` (lokaler Server, speichert und startet die
Godot-Prüfung). `data/` ist erzeugt und nicht versioniert; `.gdignore` hält Godot aus dem Ordner.
Start (oder im Browser-Pane über `.claude/launch.json` → `strassen-editor`):

```bash
python3 tools/strassen_editor/serve.py
```

Dann `http://127.0.0.1:8770` öffnen. Werkzeuge: Auswählen, Linie ziehen (Klick setzt Stützpunkte,
Doppelklick/Enter beendet, Enden rasten an Knoten/Kanten ein), Knoten verschieben, Kante löschen,
Klasse wählen. Noch nicht geprüfte Operationen erscheinen als Vorschau. Verstöße: rot; Godot-Verstöße
aus der letzten Prüfung als Ringe und in der Liste. Beim Zeichnen warnt der Editor nur, wenn
eine Kette nirgends am Netz hängt (Kurven zeigen ihren Radius). Godot meldet nach „Prüfen“ nur noch:
nicht angebunden, Ende knapp daneben, zu wenig Platz für Häuser, Kreuzungsfläche nicht baubar
(`StreetNetCheck`, Tabelle in `docs/technik/STRASSENREGELN.md`). Zwei Straßen als L werden ein Eckknoten
(Knick), gezeichnete Kurven bleiben rund, Löschen hinterlässt keine automatisch erzeugten Verbindungsstücke.
Eine Kurve, die tangential an einer Straße beginnt, bleibt eine Kante (Berührungen bis 12 m um den
Anschlusspunkt zählen nicht als Kreuzung, `GraphGeometry.ANCHOR_ZONE`); ihr gerader Zulauf an der
Kreuzung folgt bei dicht gezeichneten Linien der Sehne statt der ersten, oft schiefen Teilstrecke.

**Karte bewegen**: W/A/S/D oder Pfeiltasten (Shift = schneller, `wasd.js`), Leertaste/rechte Maustaste
+ Ziehen, Rad zoomt.

**Löschen (X)** (`loeschen.js`) gilt für alles Sichtbare: Straßen und Wege, eigene und generierte
Gebäude, Pflanzen und Pflanzflächen, Licht & Schilder, Spielorte, Viertel. Klick löscht das Objekt
unter der Maus, Ziehen wählt alles im Rechteck, Shift+Klick wählt einzeln, Entf löscht die Auswahl.
Rückgängig je Objektart (Cmd+Z). Ausgeblendete Ebenen bleiben unberührt.

**Straßenrand** (`strassenrand.js`): Straßenmöbel (Bank, Laterne, Mülleimer, Hydrant, Poller,
Fahrradständer, Litfaßsäule, Telefonzelle, Haltestelle) und Licht & Schilder rasten auf dem Gehweg
der nächsten Straße ein (Laterne am Bordstein, Bank zur Hauskante) und schauen zur Fahrbahn;
Ampeln nur bis 18 m an Kreuzungen. Auf die Fahrbahn lässt sich nichts setzen, auch keine Pflanze;
der Geist wird dann rosa. Alt = frei setzen (weiterhin nicht auf die Fahrbahn). Gesetzte Pflanzen
sind auch weit herausgezoomt sichtbar (Bäume grün, Möbel orange, Deko violett).

Ohne Server: `godot --headless --path . -s tools/dev/street_editor_export.gd` schreibt
`data/netz.json`; im Editor „Öffnen…“ wählen. „Speichern“ lädt dann die Override-Datei herunter.

Code in Godot: `StreetOverrides` (Anwenden, Protokoll), `StreetOverrideGeometry` (Schneiden,
Verschieben), `StreetEditorExport` (JSON), Tests `tests/unit/test_street_overrides.gd`.

## Vorgemerkt, nicht gebaut

Gleise, Parks/Plätze, Gebäudeflächen: werden angezeigt (Gleise, Plätze, Gebiete, Kanal), aber
nicht bearbeitet. Das Format lässt Platz für weitere `op`-Arten (`add_track`, `plaza`, …).

## Bepflanzung (Werkzeug B)

Werkzeug „Bepflanzung & Ausstattung“ (`bepflanzung.js`) auf derselben Karte: Katalog mit
Vorschaubildern (Tabs Bäume, Sträucher & Hecken, Blumen & Wiese, Möbel, Deko), Unterwerkzeuge
Setzen, Pinsel, Fläche, Linie, Rechteck, Löschen (auch Rechtsklick). Eine gezeichnete Fläche wird
ein Entwurf mit Generator-Reglern (Preset Park/Wald/Wiese/Allee/Hecke, Dichte je 100 m²,
Mindestabstand, Seitenversatz, Boden, Seed, „Neu würfeln“, „Auswahl als Mischung“) und sofortiger
Vorschau; „Übernehmen“ speichert. Cmd+Z macht im Modus nur Bepflanzung rückgängig, die
Straßen-Operationen bleiben unberührt.

Datei: `resources/city/street_plan.greenery.json` (`GreeneryData`), Stadtbau liest sie in
`CityBuildings.build()` (`GreeneryPlacements`). Generator und Ausschluss (Straßenbänder, Parkwege,
Gebäudegrundrisse) rechnet Godot: `serve.py` startet beim ersten Aufruf einmal
`tools/dev/greenery_server.gd` (headless, stdin/stdout, ~40 s Start wegen Gebäudeplanung) unter
`/api/bepflanzung*`; Vorschaubilder unter `/api/vorschaubild/<gruppe>__<modell>.png`.

## Ausbau (Raster bis Spielorte)

- **Werkzeuge:** Raster (N), Viertel (Q), Licht & Schilder (P), Spielorte (O). Gerade/Kurve: Zahl + Enter = genaue Länge/Radius.
- **Auswählen:** Shift+Klick/Ziehen = Mehrfachauswahl (löschen, verschieben, Typ ändern); bei einem Straßenstück „Parallel versetzen“.
- **Gebäude:** Modus „Ändern“ (Klick, R oder Alt+Rad dreht, „Ähnliches“ tauscht gleich große).
- **Ansicht:** 3D-Klötzchen (3, three.js lokal in `vendor/`), Verkehr (Sackgassen, Inseln, Auslastung), Vorher/Nachher (generierter Plan, `/api/netz/original`), Panel „Kennzahlen“.
- **Versionen:** Uhr-Knopf, Ablage `data/versionen/` (nicht im Git); vor dem Zurückspringen wird der Stand gesichert.
- **Neue Dateien neben dem Plan** (das Spiel liest sie noch nicht): `street_plan.districts.json`, `.props.json`, `.spots.json`.
- **Beheben:** Knopf in der Problemliste bei engen Kurven und Stummeln.
