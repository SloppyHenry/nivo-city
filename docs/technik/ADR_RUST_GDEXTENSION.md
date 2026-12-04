# ADR: Rechenlastige Weltlogik in Rust (GDExtension)

Status: Angenommen, Pilot umgesetzt (2026-12-04)

**Pilot-Ergebnis:** `StreetClip` läuft in Rust (`native/rust/src/street_clip/`), bitgleich zur GDScript-Fassung. Schlimmstes 64-m-Fenster beim Straßen-Neubau: 140 ms → 48 ms; der Zuschnitt selbst ≈ 60 ms → < 1 ms. Nächster Engpass im selben Pfad: Kreuzungsverbünde (`StreetJunction`, 25–35 ms).

## Ergebnisse nach Schritt 2 (2026-12-04)

| Kern | GDScript | Rust | Messung |
|---|---|---|---|
| Straßen-Neubau, schlimmstes 64-m-Fenster | 140 ms | 18 ms | `b3_probe` |
| davon Zuschnitt (`StreetClip`) | ≈ 60 ms | < 1 ms | `b3_probe` |
| davon Höhen der Kreuzungsverbünde | 20–32 ms | ≈ 3 ms | `b3_probe` |
| Spurnetz, Kreuzungssuche `JunctionGate` (ganze Karte) | 210 ms | 21 ms | Probe über `LaneNet` |
| Etage im Turm `mt_wohn` aufbauen | 14–18 ms | 5–12 ms | Probe über `InteriorModel.floor_data` |

Alle Kerne sind bitgleich zur GDScript-Fassung, und je ein Test prüft das. Zurückgestellt ist **Block füllen** (`BuildingFiller`, `FootprintGrid`), weil dort parallel andere Änderungen laufen. Ebenfalls noch offen ist der erste Aufbau von `StreetJunction.junction_data` für die ganze Karte (≈ 165 ms beim ersten Aufruf).

## Schritt 3: Algorithmen statt Sprache (2026-12-04)

Manche Engpässe lagen nicht an GDScript, sondern an linearen Suchen. Ein Index hat dort mehr gebracht als jede Portierung, und die Ergebnisse sind gleich geblieben:

| Stelle | Vorher | Nachher | Änderung |
|---|---|---|---|
| Block füllen bei voller Stadt (2 865 Grundrisse) | 741 ms | 21 ms | `FootprintGrid` statt Liste im `BuildingFiller` |
| Tore an Industriezäunen | 99 ms | 8 ms | `FootprintGrid` in `IndustryFence.plan_gates` |
| Erster Aufbau der Kreuzungsdaten | 162 ms | 98 ms | Kanten-Index `StreetJunction.incidence` |

Die Stadtplanung `plan_all` braucht insgesamt ≈ 2 s; der Rest steckt in Godots Polygon-Operationen und im Laden der Modelle. GPU-Last (Draw Calls, Schatten, Figuren) ist keine Sprachfrage und bleibt eigene Arbeit.

## Ausgangslage

- Spiel: Godot 4.7, rund 49 000 Zeilen GDScript in 428 Dateien unter `src/`.
- Struktur ist bereits durch `gdlintrc` geregelt: höchstens 300 Zeilen pro Datei, 40 pro Funktion, alle Dateien mit Kopfkommentar. Auf diesem Gebiet ist nichts nachzuholen.
- Java gibt es im Projekt nicht. Die GitHub-Statistik zeigt **JavaScript** aus `mockup/` und `archiv/`, das waren Browser-Prototypen und nicht das Spiel; beide Ordner sind inzwischen entfernt.
- Die Dienste `nivo-city-server` und `nivo-city-coordinator` sind schon in Rust geschrieben.

## Gemessene Engpässe (aus `docs/OFFENE_PUNKTE.md`)

| Vorgang | Heute | Ziel | Code |
|---|---|---|---|
| Endzustand nach einer Straßenänderung | 120–630 ms | < 50 ms | `src/world/streets/` (Clip, Kreuzung, Mesher) |
| Block füllen (Bau-Modus) | 250–950 ms, kalt bis 3,4 s | < 100 ms | `src/world/city/building_filler.gd`, `footprint_grid.gd` |
| Etage aufbauen (Innenraum) | 60–106 ms | ≤ 50 ms | Mesh-Schnitt und Trimesh in `src/world/interiors/` |
| Spurnetz neu bauen | ≈ 440 ms | < 100 ms | `src/world/traffic/lanes/` |
| GPU (Schatten, Post) | 10–19 ms | – | Rust hilft hier **nicht** |

Diese Vorgänge sind reine CPU-Geometrie: Polygon-Schnitte, Raster und Graphen in Schleifen. Genau dabei ist GDScript etwa 10- bis 50-mal langsamer als kompilierter Code.

## Entscheidung (vorgeschlagen)

Für diese Geometriekerne wird schrittweise eine Rust-GDExtension auf Basis von `godot-rust/gdext` eingeführt. Alles andere bleibt in GDScript: Szenen, UI, Spiellogik und Netzwerk.

1. **Pilot:** zuerst der Straßen-Endzustand (Clip und Kreuzungsflächen). Er ist der größte Engpass, hat klare Ein- und Ausgaben (Graph rein, Arrays raus) und vorhandene Unit-Tests als Referenz.
2. Die Schnittstelle bleibt schmal: Die Rust-Seite nimmt `PackedVector2Array`/`PackedFloat32Array` und gibt fertige Mesh-Arrays zurück. GDScript ruft sie über eine Klasse auf, die ihre bisherige API behält.
3. Die GDScript-Version bleibt während des Pilots als Rückfall erhalten. Ein Test prüft, dass beide Fassungen gleiche Ergebnisse liefern.
4. Übernommen wird nur, was messbar mindestens 5-mal schneller ist. Danach folgen Block füllen und dann das Spurnetz.

## Folgen

- **Plus:** Die Bau-Modus-Ruckler verschwinden voraussichtlich, die Rust-Werkzeuge sind schon im Team bekannt, und der Code lässt sich mit den Diensten teilen (z. B. Kartenprüfung auf dem Server).
- **Minus:** Für jede Plattform muss eine native Bibliothek gebaut werden (macOS arm64/x86, Windows, Linux). Die CI wird dadurch länger, und `tools/check.sh` braucht vorher einen `cargo build`-Schritt.
- **Nicht betroffen:** GPU-Last, Draw Calls und die Skelett-Animation. Dafür sind Instancing, LOD und Shader-Arbeit nötig, keine andere Sprache.
