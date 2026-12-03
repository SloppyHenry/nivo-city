# Kartenformat v2 (v1 bleibt lesbar)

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
| `spieler_start` | `{x, z, rot, gesetzt?}`; `gesetzt = true` ist der vom Werkzeug „Start“ gesetzte Spielerstart (B6-C), sonst Platzhalter `(0, 0, 0)`. |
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
| `gelaende` | **Ab v2, optional.** Höhengitter (siehe unten). Fehlt der Schlüssel, ist die Karte flach (Neontal). |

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

**Seit B7 ist die ausgelieferte Karte Neontal Version 2** (mit Gelände). Sie wird nicht mehr aus
den alten Dateien umgewandelt, sondern aus der eingefrorenen Version-1-Basis
`tools/dev/data/neontal_v1/karte.json` (Stand B1, 1:1 aus den alten Dateien) abgeleitet:

```bash
godot --headless --path . -s tools/dev/abnahme/b7_neontal_v2.gd
```

Optional `-- out:<Ordner>` (Standard `res://resources/karten/neontal`). Das Ergebnis ist bei
jedem Lauf byteweise gleich (feste Startwerte). Schritte: Nordbrücke an Broadway anschließen,
Außengebiete mit organischen Rändern, Straßen- und Gleisenden auf ≈ 50 m hinter die Gebiete
kürzen, lose Stücke unter 100 m und Lücken unter 4 m schließen, Wendehammer an echten
Sackgassen, Gelände unterlegen (`b7_terrain.gd`: Kern eben, Hügel bis ≈ 20 m, Straßen und Gleise
bleiben unter den Grenzen von `StreetGrades`). `tools/dev/abnahme/b7_check_map.gd` druckt die
„Spielbereit?“-Befunde einer Karte.

Der alte Umwandler `tools/dev/karten/map_convert_neontal.gd` bleibt für den alten Pfad (Basis-Stand B1,
`test_map_neontal.gd` vergleicht die Basis mit dem alten Plan). Ändert jemand die Karte, ändert
sich ihr SHA-256 und damit der Schlüssel des Planungs-Caches (`PlanCache.key_for`); der alte Cache
wird verworfen (`test_neontal_v2.gd`).

## Gelände (v2, `gelaende`)

Ein Pixel-Höhengitter (`HeightField`, `TerrainCodec` in `src/world/terrain/`), aufgebaut aus
Zellen von `zelle` Metern (Standard 8). Der Schlüssel fehlt, solange nichts gemalt oder erzeugt
wurde; dann bleibt die Datei **Version 1** und byteweise wie vorher.

| Schlüssel | Inhalt |
|---|---|
| `ursprung` | `[x, z]` der linken oberen Ecke des Gitters in Metern. |
| `zelle` | Zellkante in m (2 … 64). |
| `breite`, `tiefe` | Zellen in x und z (je ≥ 2, zusammen höchstens 1 000 000). |
| `hoehe` | base64 von Deflate(float32-Bytes, `breite·tiefe` Werte, Meter über der Straßenebene, zeilenweise). |
| `wasser` | base64 von Deflate(Bytes, 0 = Land, 1 = Wasser). |
| `boden` | base64 von Deflate(Bytes, 0 Wiese, 1 Feld, 2 Wald, 3 Ödland). |

**Versionsregel:** `MapData.VERSION` ist 2. Der Schreiber legt `version: 2` nur ab, wenn
`gelaende` vorhanden ist, sonst 1. Das Spiel liest 1 und 2 und lehnt alles darüber ab (ein
altes Spiel lehnt v2-Karten also ab, statt sie flach zu zeigen). `MapValidator` prüft Maße,
Zellgröße, Zellzahl, base64-Zeichen und entpackt die drei Felder einmal; schlägt das fehl,
wird die Karte abgelehnt. Alles bleibt reine Daten, nie Code.

**Folgen im Spiel:** Wasser liegt auf −0,4 m (Zellen darunter oder mit `wasser` = 1 sind Wasser).
Straßen und Gleise bekommen ihre Höhe aus dem Gitter (nie unter 0, geglättet, Knoten fest);
die Karte speichert diese Höhen nicht, sie werden beim Laden abgeleitet. Häuser stehen auf dem
tiefsten Punkt ihres Grundrisses. Böschungen entstehen über `ConformedHeight` im Geländemesh.
