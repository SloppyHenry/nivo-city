# Kartenformat v1

Eine Karte ist ein Ordner mit `karte.json` und optionalen Bilddateien. Das Spiel
liest nur Text und Bilder: **nie Code, keine Ressourcen, keine Skripte** laden.
Es wird ausschließlich `JSON.parse_string` verwendet, nie `load()` oder
`ResourceLoader` für Karteninhalte; Modellnamen bleiben reine Zeichenketten.
Aufbau: `MapData` (`src/world/maps/map_data.gd`), Übersetzung in den Straßenplan
über `MapPlan`, Prüfung durch `MapValidator`, Dateizugriff über `MapStore`.
`MapSource` (`src/world/maps/map_source.gd`) entscheidet, ob das Spiel für den
Standardplan die Karte Neontal oder den alten Pfad (`street_plan.json` plus
Overrides) benutzt; mit `MapSource.enabled = false` gilt immer der alte Pfad.

## Ordner

| Ort | Zweck |
|---|---|
| `user://karten/<name>/` | Karten der Spieler:innen. `<name>`: `[a-zA-Z0-9_-]`, 1–40 Zeichen; `../` wird abgelehnt (`MapStore.user_dir`). Die Datei liegt direkt im Ordner: `user://karten/<name>/karte.json`. |
| `res://resources/karten/neontal/` | Mitgelieferte Karte „Neontal“ (Standardplan des Spiels), erzeugt aus den Dateien unter `res://resources/city/`. |

Neben `karte.json` können liegen: `hoehe.png` (Höhenfeld), `viertel.png`
(gemalte Viertel), `vorschau.png` (Vorschaubild). Sie sind v1 noch nicht
ausgewertet, aber reserviert (`MapData.EXTRA_FILES`).

## Schlüssel von `karte.json`

| Schlüssel | Inhalt |
|---|---|
| `version` | Formatversion, aktuell `1`. |
| `name` | Anzeigename der Karte. |
| `groesse` | `{breite, tiefe}` in Metern (Ausdehnung der Karte). |
| `grenzen` | `[x0, z0, x1, z1]`, bebauter Bereich in der xz-Ebene. |
| `kern_halb` | Halbe Kantenlänge des Kerns in Metern (Plan-Meta `half_extent`). |
| `startwert` | Zufallsstartwert der Karte. |
| `spieler_start` | `{x, z, rot}`; v1 Platzhalter `(0, 0, 0)`, noch ungenutzt. |
| `max_steigung` | Liste mit höchstens 12 Steigungsgrenzen je Klasse (leer = Standard D9). |
| `knoten` | Liste `{id, x, z, y}`; Endpunkte der Segmente, `id` eindeutig. |
| `segmente` | Liste `{id, a, b, class, kind, name, points}`; `a`/`b` = vorhandene Knoten-IDs, `points` = höchstens 5 000 innere Punkte `[x, z, y]` (Polylinie, Endpunkte liegen in `knoten`). `kind`: `strasse`, `parkweg`, `gleis`, `bruecke`; `parkweg` = Fuß-/Schotter-/Waldweg, `gleis` = Schiene, `bruecke` = über das Kanalband. |
| `gebiete` | Liste `{name, rect, polygon}`; `rect` = `[x0, z0, x1, z1]`, `polygon` = `[[x, z], …]`. |
| `kanal` | `[x0, z0, x1, z1]` des Kanalbands oder leere Liste. |
| `plaetze` | Liste `{name, x, z, kind, radius, rx, ry, angle_deg}`; `kind`: `bw` (Broadway-Ellipse) oder `rund`. |
| `tore` | Liste `{name, x, z}` der Anschlüsse nach außen. |
| `wendehammer` | Liste `{x, z, radius}`. |
| `gebaeude` | `{gesetzt, entfernt, startwert}`: gesetzte Häuser `{key, x, z, rot}`, entfernte Generatorhäuser `{x, z}`, Startwert der Gebäudeplanung. |
| `gruen` | `{flaechen, objekte}`: Grünflächen `{points: [[x, z], …]}` (mindestens 2 Punkte) und Einzelpflanzen `{key, x, z}` (Aufbau wie `GreeneryData`). |
| `props` | Liste `{typ, x, z, rot, text?}` der Kleingegenstände; `text` nur bei Schildern. |
| `viertel` | Liste gemalter Viertel (v1 freie Einträge, beliebige Objekte). |

Alle Koordinaten sind Meter, `y` ist die Höhe (D9: Stadt zunächst flach).
`class` ist ein Klassenname aus `StreetPlanData.CLASS_NAMES` (`MAIN`,
`BOULEVARD`, `GRID`, …), bei `gleis` leer. Segmente sind Polylinien; Kurven,
Einbahnstraßen und Tunnel gibt es in v1 noch nicht.

## Validierung (`MapValidator`, `MapStore`)

- Datei höchstens **16 MiB** (`MapData.MAX_BYTES`); größere Dateien werden abgelehnt.
- Alle Zahlen endlich und innerhalb der **Weltgrenze ±20 000 m**; `id`/`a`/`b`
  ganze Zahlen, jedes Segment verweist auf vorhandene Knoten (doppelte IDs
  verboten). Alle oben genannten Schlüssel müssen vorhanden sein; `grenzen`
  und `kanal` sind entweder leer oder haben genau 4 Zahlen.
- Listenlimits: höchstens 100 000 Knoten und Segmente, 5 000 Punkte je
  Polylinie/Polygon, 300 000 Einträge je Liste, 200 Zeichen je Text,
  höchstens 12 Werte in `max_steigung`.
- `kind` nur `strasse`/`parkweg`/`gleis`/`bruecke`, Platzart nur `bw`/`rund`;
  Gebäude- und Grün-Modellnamen nur `[a-z0-9_]+(/[a-z0-9_]+)+` (mindestens ein
  Schrägstrich, z. B. `hochhaeuser/artdeco`). Keine `..`, keine Pfade, kein Code.
- **Versionsprüfung:** `version` fehlt, ist keine Zahl, `< 1` oder größer als
  `MapData.VERSION` → Ablehnung mit Fehlermeldung. Es wird nur JSON gelesen
  (`JSON.parse_string`), nie `load()`/`ResourceLoader`.
- Fehler werden gesammelt (höchstens 20 Zeilen) und in `MapStore.last_errors`
  gemeldet; die Karte wird dann nicht geladen. `MapStore.save_map` prüft vor dem
  Schreiben mit demselben Prüfer und legt den Ordner nötigenfalls an.

## Neontal neu erzeugen

Der Umwandler liest bewusst den **alten** Pfad (`street_plan.json` plus
Overrides, Gebäude-, Grün-, Prop- und Vierteldateien) und schreibt daraus die
Karte. Nach Editor-Änderungen an den alten Dateien erneut laufen lassen:

```bash
godot --headless --path . -s tools/dev/map_convert_neontal.gd
```

Optional `-- out:<Ordner>` (Standard `res://resources/karten/neontal`). Der
Lauf meldet Knoten-, Segment-, Gebiet- und Gebäudezahlen; `check.sh` prüft danach
die Gleichheit von alter und neuer Lesart (`tests/unit/test_map_neontal.gd`).
