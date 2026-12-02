# Konzept: Betretbare Innenräume (Etappe GI)

Stand 2026-12-02. Auftrag: `docs/AUFTRAG_SPIELER.md`, Abschnitt GI. Spielidee: `docs/SPIELKONZEPT.md` (Wohnung als Hub, Läden, Wache, Gericht, Gefängnis als Orte).

## 1. Ist-Stand (untersucht)

Ablage: Die Innenraum-Pakete (`neonpixel-gastro`, `-justiz`, `-wohnen`, `-moebel`) liegen unter `assets/models/innen/<paket>/`, nicht direkt unter `assets/models/`, damit der Gebäudekatalog des Bau-Modus (scannt eine Ordnerebene) Möbel und Wohnungen nicht als Gebäude führt. Ob Lokale und Justizbauten auch in der Stadt stehen, entscheidet Phase B oder die Stadtplanung.

Blender liefert begehbare Gebäude mit getrennten Meshes `<name>_aussen`, `<name>_innen`, `<name>_fern` (Root-Extra `aufteilung="aussen_innen"`). Das Spiel verwirft `_innen` beim Laden (`BuildingAssets.SKIP`, `CityBuildings._instance`). Die Figur kollidiert nur mit Grundstücks-Rechtecken.

Gemessen an den GLBs (Godot-Import, Dreiecke nah):

| Modell | Grundriss | Etagen | außen | innen | Lichter | Türen |
|---|---|---|---|---|---|---|
| `innen/gastro/pommesbude` | 11 × 9 m | 1 | 1 462 | 906 | 3 Omni | `tuer_bude`, Klappe |
| `innen/justiz/polizeiwache` | 19 × 16 m | 1 | 1 972 | 3 672 | Omni je Raum | `tuer_eingang_l/_r`, 4 Zellen, Rolltor |
| `innen/justiz/zellenblock` | – | 3 Ebenen | – | ≈ 11 500 | – | 72 Gittertüren |
| `hochhaeuser/mt_wohn` | 14 × 18 m | 29 | 28 822 | **54 774** | 1 je Flur und Etage | Eingang l/r, Wohnungstüren, 2 Aufzüge mit `halte_z_m` |
| `innen/wohnen/einzimmer` | 5 × 7 m | – | – | 532 (nur innen) | Slots | Öffnung `tueren_json` |

Weitere Befunde:
- Alle Etagen eines Hochhauses stecken in **einem** `_innen`-Mesh (Etagenhöhe `etagenhoehe_m` = 3 m, Boden je Etage bei `n · 3 + 0,25`).
- Root-Extras liefern `etagen`, `aufzuege` (Kabine, Lage, Haltehöhen), `raeume` (`etage`, `typ`, Rechteck, `boden_z`), `eingang` (`vorn`), `nutzung`, `dienst`.
- **Fehler der Blender-Seite:** Türblätter (`*_tuer_*`, `*_lifttuer_*`, Klappe, Rolltor) haben im GLB keine Verschiebung, ihr Scharnier liegt im Ursprung. Die Tür-Lage lässt sich darum nicht aus den Türknoten lesen → Wunsch **B98** (Knoten-Translation = Scharnier). Bis dahin: Türöffnungen aus der Außenhülle erkennen (Abschnitt 4) und in Daten festschreiben.
- Wohnungen (`neonpixel-wohnen`) sind reine Innenräume ohne Fassade, Raster 1 m, Steckplätze für Licht und Wand.

## 2. Grundentscheidung: Übergang mit Blende, Innenraum am echten Ort

| | nahtlos (Innenleben im Umkreis nachladen) | **eigene Innen-Instanz mit Blende (gewählt)** |
|---|---|---|
| Last in der Stadt | jedes nahe Gebäude trägt innen mit (Hochhaus 55 k Dreiecke), Stadt ist schon CPU-gebunden bei 16,7 ms | nur **ein** Innenraum, nur **eine** Etage zur Zeit |
| Kollision | Trimesh für viele Gebäude gleichzeitig | eine Etage, ≤ 4 000 Dreiecke |
| Mehrspieler | „wer ist wo“ unscharf (Fenster, Türschwelle) | klarer Ort `gebaeude`/`stock`, Sichtbarkeit trivial |
| Kamera | Third-Person-Kamera klemmt an Wänden, Fassade muss je Gebäude weg | Fassade des einen Gebäudes aus, Kamera mit kurzem Arm |
| Gefühl | ohne Bruch | 0,3 s Blende an der Tür |

Begründung: Die Leistungsbudgets (MASTERPLAN 4) lassen kein Innenleben für viele Gebäude zu, und im Mehrspieler darf die Stadt nie pausieren. Darum ist die „Instanz“ **logisch**, nicht räumlich: Der Innenraum wird an der echten Lage des Gebäudes gebaut, die Fassade dieses Gebäudes und seine Fernstufe werden ausgeblendet, die Stadt läuft weiter (Fenster zeigen die echte Nacht). Bürger und Verkehr bleiben, werden in Phase B aber im Innenraum gedrosselt (Aktivitätsstufe), weil man sie kaum sieht.

Ablauf: Figur steht an einer Tür → Interaktionstaste → Blende aus (0,3 s) → Innenraum bauen (Ziel ≤ 50 ms; Phase A misst 10–106 ms, darum in Phase B Etagen cachen bzw. während der Blende im Hintergrund bauen) → Figur auf den Ankunftspunkt hinter der Tür → Blende ein. Hinaus genauso, Figur landet vor der Tür.

**Wohnungen** haben keine Fassade. Sie werden als eigene Instanz unter der Karte gebaut (`y = −400 m`, je Spieler-Wohnung ein eigener Platz), die Stadt wird dabei ausgeblendet und gedrosselt (nur Fensterflächen als Neon-Material). Die Wohnungstür im Hochhaus-Flur führt dorthin.

## 3. Stockwerke

- Das `_innen`-Mesh (und die Außenhülle für Wände/Fenster) wird beim Betreten **in Etagen geschnitten**: Dreieck gehört zur Etage `floor((mittel_y − 0,05) / etagenhoehe)`. Gezeigt und kollidiert wird nur die aktuelle Etage samt ihrer Decke; das kostet je Etage eines `mt_wohn` rund 1 900 Dreiecke innen.
- **Aufzug = Stockwerkswahl**: In der Kabine (Lage aus `aufzuege`) öffnet die Interaktion eine Liste der Etagen. Wahl → Blende → neue Etage bauen → Figur an derselben Kabinenlage auf der neuen Höhe. Die Kabinentüren und das Fahren selbst zeigen wir nicht (spart Zeit, keine Physik im Schacht).
- **Treppenhaus**: In Phase A nicht stufenweise begehbar über Etagen hinweg; Treppenhaus-Tür wirkt wie der Aufzug (eine Etage hoch/runter). Einstöckige Häuser mit inneren Treppen (Restaurant, Zellenblock) bekommen die ganze Höhe als **eine** Etage (Datenfeld `ganz: true`), dort sind die Voxeltreppen (Stufe 0,25 m) mit der Kapsel begehbar.

## 4. Welche Gebäude betretbar sind: Daten

Datei `resources/interiors/innenraeume.json`, ein Eintrag je Modell (`gruppe/modell`):

```json
{"innen/gastro/pommesbude": {"art": "laden", "ganz": true,
  "tueren": [{"name": "bude", "x": 3.3, "z": 4.6, "richtung": [0, 1]}]}}
```

- Nur gelistete Modelle sind betretbar. Fehlt ein Eintrag, bleibt das Gebäude zu (auch wenn es `_innen` hat).
- `art`: `laden`, `lokal`, `dienst` (Wache, Gericht, Bank), `wohnhaus`, `wohnung`, `gefaengnis`. Später hängen Jobs und Läden daran.
- `tueren`: Lage im Modell (Godot lokal, Mitte der Öffnung am Boden), `richtung` nach außen (xz). Erzeugt von `tools/dev/innenraum_tueren.gd`, das Öffnungen in der Außenhülle bei 1 m Höhe sucht (Lücke ≥ 0,9 m ohne Geometrie); von Hand prüfbar und korrigierbar. Mit B98 wird das Werkzeug aus den Türknoten lesen.
- `stock_start`: Etage beim Betreten (Standard 0). `ganz`: keine Etagen schneiden.

## 5. Kollision innen

Aus den Voxel-Meshes der aktuellen Etage (innen **und** Außenhülle, damit Außenwände und Fenster halten) ein `ConcavePolygonShape3D` in einem `StaticBody3D` (Ebene 1, wie die Welt). Türblätter sind in Phase A offen gedacht (nicht kollidierend). Aufzugsschächte bekommen auf der aktuellen Etage eine Bodenplatte (die Kabine wird nicht gebaut, sonst fällt man in den Schacht). Die Figur ist eine Kapsel (`CharacterBody3D`, Radius 0,3 m, Höhe 1,7 m, Stufenhöhe über `floor_snap`/Treppen-Hilfe 0,3 m). Prüfgröße: Aufbau ≤ 20 ms je Etage.

## 6. Licht innen (immer Nacht)

- Die `OmniLight3D` aus dem GLB, aber nur die der aktuellen Etage (nach Höhe); Schatten aus, höchstens 8. Sie kommen in Blender-Watt (Energie ≈ 3 000, Reichweite 4 096 m) und werden auf Energie 0,8, Reichweite 6 m normiert (Farbe bleibt).
- Grundlicht innen: ein schwaches warmes Füll-Omni je Raum aus `raeume` (Farbe `NeonPalette.LAMP_WARM`, Energie 0,4), damit unbeleuchtete Ecken nicht schwarz sind. Leuchtende Materialien (`vx_neon_*`, `vx_glaslicht_*`) bleiben emissiv, der Glow der Stadt-Umgebung wirkt weiter.
- Wohnungen: Licht über `licht_slots_json` (Deckenmitte), Stimmung später im Möbel-Editor.

## 7. Mehrspieler

- Der Server führt je Spieler `ort = {"gebaeude": "<platz-id>", "stock": n}` oder leer (draußen). `<platz-id>` ist die Kennung des Gebäudes auf der Karte (Modell + Lage), für Wohnungen `wohnung:<spieler_id>`.
- Neue Anfrage `betreten` / `verlassen` / `stock_waehlen`; der Server prüft Abstand zur Tür (≤ 3 m) und dass das Modell betretbar ist, antwortet mit dem neuen Ort.
- `mitspieler` enthält nur Spieler am **selben Ort** (draußen sieht man niemanden, der drinnen ist, und umgekehrt). Positionen innen sind Weltkoordinaten (der Innenraum liegt am echten Ort), die Bewegungsprüfung bleibt gleich; beim Wechsel setzt der Server den Wegvorrat zurück (Sprung an die Tür ist gewollt).
- Fremde Wohnungen nur auf Einladung (später); Verbrechen in Wohnungen anderer erst mit G6.

## 8. Wohnung des Spielers

Eigene Instanz unter der Karte (Abschnitt 2) aus `innen/wohnen/<typ>` mit Möbel-Raster aus `raster_m` und `zellen_json`. Möbel liegen im Spielstand als Liste `{teil, zelle, drehung}`; Phase A stellt nur fest platzierte Testmöbel aus `neonpixel-moebel` auf, um Raster und Leistung zu prüfen. Der Möbel-Editor kommt später (Prinzip wie der Bau-Modus).

## 9. Code-Aufteilung

Neu unter `src/world/interiors/` (keine Änderung an Stadt, Spieler oder Netz in Phase A):

| Datei | Aufgabe |
|---|---|
| `interior_catalog.gd` | liest `innenraeume.json`, liefert Einträge, prüft Felder |
| `interior_mesh.gd` | holt `_innen`/`_aussen` aus dem GLB, schneidet Etagen |
| `door_finder.gd` | sucht Türöffnungen in der Außenhülle (Werkzeug, Tests) |
| `interior_room.gd` | Node: baut eine Etage (Meshes, Kollision, Licht), wechselt Etagen, liefert Ankunftspunkte, misst Aufbauzeit |

Phase B: `InteriorPortal` an den Türen in der Stadt, Interaktionstaste, Blende, Fassade aus, Kamera-Arm kurz, Server-Ort, Mitspieler-Filter.
