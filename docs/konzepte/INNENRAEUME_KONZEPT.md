# Konzept: Betretbare Innenräume (Etappe GI)

Stand 2026-12-02. Auftrag: `docs/AUFTRAG_SPIELER.md`, Abschnitt GI. Spielidee: `docs/konzepte/SPIELKONZEPT.md` (Wohnung als Hub, Läden, Wache, Gericht, Gefängnis als Orte).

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
- **Fehler der Blender-Seite:** Türblätter (`*_tuer_*`, `*_lifttuer_*`, Klappe, Rolltor) haben im GLB keine Verschiebung, ihr Scharnier liegt im Ursprung. Die Tür-Lage lässt sich darum nicht aus den Türknoten lesen → Wunsch **B103** (Knoten-Translation = Scharnier). Bis dahin: Türöffnungen aus der Außenhülle erkennen (Abschnitt 4) und in Daten festschreiben.
- Wohnungen (`neonpixel-wohnen`) sind reine Innenräume ohne Fassade, Raster 1 m, Steckplätze für Licht und Wand.

## 2. Grundentscheidung: Mischform (Leitlinie des Teams, 2026-12-02)

Die erste Fassung wollte jeden Innenraum hinter einer Blende. Das Team hat eine Mischform festgelegt; sie wird so umgesetzt:

| Ort | Art | Ablauf |
|---|---|---|
| **Erdgeschoss** (Läden, Lokale, Wache, Lobbys) | **nahtlos** | Nähert sich die Figur einer Tür (≤ 25 m und Blick grob zur Tür), lädt ein Hintergrund-Thread GLB und Etage 0 (`ResourceLoader.load_threaded_request`, danach Schnitt und Kollision im `WorkerThreadPool`). Liegt die Etage bereit, erscheint `_innen` an Ort und Stelle; die Außenhülle der Stadt bleibt stehen, man geht ohne Ladebild hinein. Drinnen: Innenlicht an, Stadt in der Ferne gröber (Phase B, Aktivitätsstufe), Kamera am SpringArm rückt an Wände heran. Weiter als 35 m weg: nach 5 s freigeben. |
| **Obere Etagen** von Hochhäusern | **Aufzug** | Interaktion in der Kabine → Türen zu (Stockwerkswahl), die Zielestage wird im Hintergrund gebaut, frühestens nach 1 s Fahrt und erst wenn sie fertig ist, öffnen die Türen auf der neuen Etage. Nie mehrere Etagen gleichzeitig im Baum. |
| **Sonderorte**: Gefängnis, Gerichtssaal, eigene Wohnung | **Instanz mit Blende** | Tür → Blende (0,3 s, Laden im Hintergrund) → eigener Ort unter der Karte (`y = −400 m`, je Instanz ein Platz) mit Außenhülle → Blende auf. Die Stadt wird dabei ausgeblendet und gedrosselt. |

Was sie gemeinsam haben: Etagendaten (Teil-Meshes, Trimesh-Formen, Lichtliste) baut **immer** ein Hintergrund-Thread; der Hauptthread hängt nur fertige Ressourcen an Nodes. Ein kleiner LRU-Cache hält die letzten 4 Etagen (Modelle mit). Von außen bleiben nur die vorhandenen Fensterleuchten der Außenhülle sichtbar; ein geladenes Erdgeschoss sieht man durch Tür und Schaufenster.

**Ziel:** kein Ruckler beim Betreten: kein Bild über 33 ms beim Annähern, Hineingehen, Aufzugfahren und an der Blende. Gemessen in der Testszene.

Warum die Last trotzdem passt: Es gibt höchstens ein nahtloses Erdgeschoss pro Tür in der Nähe (Pommesbude 906, Wache 3 672 Dreiecke innen) und nie einen ganzen Turm (55 k).

## 3. Stockwerke

- Das `_innen`-Mesh (und für die Kollision die Außenhülle) wird in Etagen geschnitten: Ein Dreieck gehört dazu, wenn es das Höhenband `[n · etagenhöhe, (n+1) · etagenhöhe]` berührt (durchgehende Schachtwände gehören so zu jeder Etage). Je Etage eines `mt_wohn` rund 3 000 Dreiecke.
- **Aufzug = Stockwerkswahl** (Lage aus `aufzuege`). Kabinentüren und Fahrt zeigen wir nicht; der Kabinenboden ist eine Kollisionsplatte, sonst wäre der Schacht ein Loch.
- **Treppenhaus** zwischen Etagen ist nicht begehbar. Häuser mit inneren Treppen (Restaurant, Zellenblock) gelten als eine Etage (`ganz: true`).
- Die Außenhülle wird innen nur in Instanzen gezeichnet; nahtlos und im Aufzug steht sie schon als Stadtgebäude da und dient innen nur als Kollision.

## 4. Welche Gebäude betretbar sind: Daten

Datei `resources/interiors/innenraeume.json`, ein Eintrag je Modell (`gruppe/modell`):

```json
{"innen/gastro/pommesbude": {"art": "laden", "ganz": true,
  "tueren": [{"name": "bude", "x": 3.3, "z": 4.6, "richtung": [0, 1]}]}}
```

- Nur gelistete Modelle sind betretbar. Fehlt ein Eintrag, bleibt das Gebäude zu (auch wenn es `_innen` hat).
- `art`: `laden`, `lokal`, `dienst` (Wache, Gericht, Bank), `wohnhaus`, `wohnung`, `gefaengnis`. Später hängen Jobs und Läden daran.
- `tueren`: Lage im Modell (Godot lokal, Mitte der Öffnung am Boden), `richtung` nach außen (xz). Erzeugt von `tools/dev/innenraum/innenraum_tueren.gd`, das Öffnungen in der Außenhülle bei 1 m Höhe sucht (Lücke ≥ 0,9 m ohne Geometrie); von Hand prüfbar und korrigierbar. Mit B103 wird das Werkzeug aus den Türknoten lesen.
- `stock_start`: Etage beim Betreten (Standard 0). `ganz`: keine Etagen schneiden.

## 5. Kollision innen

Aus den Voxel-Meshes der aktuellen Etage (innen **und** Außenhülle, damit Außenwände und Fenster halten) ein `ConcavePolygonShape3D` in einem `StaticBody3D` (Ebene 1, wie die Welt). Türblätter sind in Phase A offen gedacht (nicht kollidierend). Aufzugsschächte bekommen auf der aktuellen Etage eine Bodenplatte (die Kabine wird nicht gebaut, sonst fällt man in den Schacht). Die Figur ist eine Kapsel (`CharacterBody3D`, Radius 0,3 m, Höhe 1,7 m, Stufenhöhe über `floor_snap`/Treppen-Hilfe 0,3 m). Prüfgröße: Aufbau ≤ 20 ms je Etage.

## 6. Licht innen (immer Nacht)

- Die `OmniLight3D` aus dem GLB, aber nur die der aktuellen Etage (nach Höhe); Schatten aus, höchstens 8. Sie kommen in Blender-Watt (Energie ≈ 3 000, Reichweite 4 096 m) und werden auf Energie 0,8, Reichweite 6 m normiert (Farbe bleibt).
- Grundlicht innen: ein schwaches warmes Füll-Omni je Raum aus `raeume` (Farbe `NeonPalette.LAMP_WARM`, Energie 0,4), damit unbeleuchtete Ecken nicht schwarz sind. Leuchtende Materialien (`vx_neon_*`, `vx_glaslicht_*`) bleiben emissiv, der Glow der Stadt-Umgebung wirkt weiter.
- Wohnungen: Licht über `licht_slots_json` (Deckenmitte), Stimmung später im Möbel-Editor.

## 7. Mehrspieler

- Der Server kennt je Spieler nur `ort = {"gebaeude": "<platz-id>", "stock": n}` oder leer (draußen). Nahtlos meldet der Client den Wechsel beim Durchschreiten der Tür. `<platz-id>` ist die Kennung des Gebäudes auf der Karte (Modell + Lage), für Wohnungen `wohnung:<spieler_id>`.
- Neue Anfrage `betreten` / `verlassen` / `stock_waehlen`; der Server prüft Abstand zur Tür (≤ 3 m) und dass das Modell betretbar ist, antwortet mit dem neuen Ort.
- `mitspieler` enthält nur Spieler am **selben Ort** (draußen sieht man niemanden, der drinnen ist, und umgekehrt). Positionen innen sind Weltkoordinaten (der Innenraum liegt am echten Ort), die Bewegungsprüfung bleibt gleich; beim Wechsel setzt der Server den Wegvorrat zurück (Sprung an die Tür ist gewollt).
- Fremde Wohnungen nur auf Einladung (später); Verbrechen in Wohnungen anderer erst mit G6.

## 8. Wohnung des Spielers

Sonderort mit Blende (Abschnitt 2) aus `innen/wohnen/<typ>` mit Möbel-Raster aus `raster_m` und `zellen_json`. Möbel liegen im Spielstand als Liste `{teil, zelle, drehung}`; Phase A stellt nur fest platzierte Testmöbel aus `neonpixel-moebel` auf, um Raster und Leistung zu prüfen. Der Möbel-Editor kommt später (Prinzip wie der Bau-Modus).

## 9. Code-Aufteilung

Neu unter `src/world/interiors/` (keine Änderung an Stadt, Spieler oder Netz in Phase A):

| Datei | Aufgabe |
|---|---|
| `interior_catalog.gd` | liest `innenraeume.json`, liefert Einträge, prüft Felder |
| `interior_mesh.gd` | holt `_innen`/`_aussen` aus dem GLB, schneidet Etagen (threadfest) |
| `interior_model.gd` | Metadaten eines Modells, baut Etagendaten (Meshes, Formen, Lichter), threadfest |
| `interior_loader.gd` | Node: Hintergrund-Laden (ResourceLoader-Thread + WorkerThreadPool), LRU-Cache |
| `interior_room.gd` | Node: hängt fertige Etagendaten an (nur Hauptthread-Arbeit), Ankunft, Aufzüge |
| `door_finder.gd` | sucht Türöffnungen in der Außenhülle (Werkzeug, Tests) |
| `interior_collision.gd` | Etagen-Kollision, Türdurchgang freigeschnitten, Rampe auf den Innenboden (threadfest) |
| `interior_look.gd` | Innen-Materialien (Neon gedämpft, Fenster klar), nur Hauptthread |
| `interior_lift.gd` | sichtbare Kabine mit Schiebetüren |
| `interior_streamer.gd` | Mischform: Vorladen, Freigabe, `ride_lift`, `open_instance` |
| `interior_lift_panel.gd` | Tastenfeld in der Kabine, Nahansicht, Taste W (Wohnung) |
| `interior_game.gd` | Phase B: Einbau ins Spiel (Gebäude aus den Stadt-Stapeln, Figur, Interaktion, Ort) |
| `interior_body.gd` | Phase B: Figur drinnen (Kugel gleitet an Wänden, Boden per Strahl), Kamera vor Wänden |
| `interior_city_shell.gd` | Phase B: eine MultiMesh-Instanz der Stadt-Hülle weg- und zurückschalten |
| `interior_home.gd` | Phase B: eigene Wohnung mit Blende (Daten `wohnungen.json`) |
| `src/game/server/server_place.gd` | Phase B: Ort je Spieler prüfen, gleicher Ort, eigene Wohnung |

Regel: Im Thread keine Materialien anlegen oder ändern (Verklemmung mit dem Hauptthread).

Phase B (umgesetzt, siehe FORTSCHRITT GI B.1–B.3): Türen der Stadtgebäude als Vorlade-Auslöser, Interaktion (Aufzug, Wohnung), Blende, Third-Person-Kamera innen, Server-Ort, Mitspieler-Filter. Offen: Stadt drinnen gröber (Aktivitätsstufe), Lokale/Justiz in der Stadt.
