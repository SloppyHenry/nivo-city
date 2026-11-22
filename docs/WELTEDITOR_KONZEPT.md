# Welteditor neu: Bau-Modus im Spiel

Stand 2026-11-22. Anlass: Der Browser-Editor (`tools/strassen_editor/`) fühlt sich behäbig, unsauber
und unintuitiv an; Gebäude und Assets sieht man nicht so, wie sie im Spiel stehen; das Gelände gefällt nicht.
Mockup zum Ausprobieren: `mockup/bau_modus.html` (Server `mockup` aus `.claude/launch.json`,
dann `http://127.0.0.1:8765/mockup/bau_modus.html`). Das Mockup ist eine Browser-Attrappe für die
**Bedienung**; Klötze stehen für die echten Modelle.

## 1. Befund (gemessen am 22.11.)

| Beobachtung | Messung | Ursache |
|---|---|---|
| Gebäude-Werkzeug zeigt „Lade Gebäude …“ | **~48 s** bis die Umrisse erscheinen | Zwei headless-Godot-Prozesse (`building_server.gd`, `greenery_server.gd`) planen beim Start die ganze Stadt |
| Nach jeder Straßenänderung „Prüfen“ | **~10 s** Godot-Lauf (`street_editor_export.gd`) | Wahres Ergebnis (Breite, Kreuzung, Häuser) kennt nur Godot |
| Straße beim Ziehen | dünne Linie ohne Breite, Häuser im Weg bleiben stehen | JS kennt Breite, Kreuzungsflächen und Bauplätze nicht |
| Gebäude auf der Karte | orange Umrisse; 3D-Ansicht = einfarbige Klötze | Modelle (GLB) laufen nur in Godot |
| Straßen-Datenmodell | 119 geometrische „Änderungen“ über dem Generator-Plan | Operationen können ins Leere laufen; Häuser springen beim Neu-Generieren |
| Code | ~45 JS-Dateien, 3 Python-APIs, Logik doppelt (JS + GDScript) | Editor und Spiel sind sich oft nicht einig |

**Kern:** Der Editor ist ein zweites Programm, das das Spiel nachahmt und es für jede Wahrheit
fragen muss. Das macht ihn langsam und ungenau, egal wie viel man an der Oberfläche poliert.

## 2. Entscheidung: Bau-Modus im Spiel (Godot, zur Laufzeit)

| Weg | Plus | Minus |
|---|---|---|
| Browser-Editor weiterbauen | vorhanden, schnelle UI | bleibt Nachbau; echte Modelle, Licht und Kreuzungen nie 1:1; Wartezeiten bleiben |
| Godot-**Editor**-Plugin (`@tool`, `EditorPlugin`) | echte Szene im Godot-Editor | Godot-Editor-Bedienung statt Spiel-Gefühl; Plugin-Code und Spiel-Code driften; schwer für „Probefahrt“ |
| **Bau-Modus im Spiel** (empfohlen) | gleiche Szene, gleiche Meshes, gleiches Licht; Probefahrt per Taste; ein Code-Pfad; später Spielfeature | UI in Godot bauen; Neubau muss schnell und lokal werden |

Der Bau-Modus ist eine Kamera (Draufsicht, schräg, frei zoombar) plus Werkzeug-Dock über der laufenden
Stadt. `StreetLiveReload` zeigt, dass der Neubau im Spiel grundsätzlich geht; heute baut er aber das
ganze Netz neu und lässt Häuser, Laternen und Verkehr alt.

## 3. Datenmodell: das Netz ist die Quelle

- `resources/city/street_net.json`: **Knoten** (id, x, z, Höhe) und **Segmente** (id, a, b, Kontrollpunkt
  der Bézier-Kurve oder gerade, Typ, Einbahn, Brücke/Tunnel). Keine Override-Liste mehr.
- Einmalige Umstellung: Generator-Plan + 119 Overrides **einmal** in `street_net.json` backen
  (`StreetOverrides` ist dafür schon da). Danach ist der Generator nur noch ein Werkzeug
  („Gebiet generieren“), nicht mehr die Grundlage.
- Gebäude: Viertel-Karte (Raster, wie im Mockup) + Liste der von Hand gesetzten/entfernten Häuser.
  Wachsen = `BuildingFiller` an der Straßenfront, mit Startwert, also reproduzierbar.
- Bepflanzung, Licht & Schilder, Spielorte: bestehende Dateien bleiben.

## 4. Straßenwerkzeug wie Cities: Skylines, plus

Im Mockup umgesetzt und testbar:
- **Gerade** (verkettet), **Kurve** (Start · Richtung · Ende; die nächste Kurve geht tangential weiter),
  **Raster** (Rechteck aufziehen, Blockgröße), **Umbauen** (Typ einer Straße per Klick ändern).
- Vorschau in **voller Breite** mit Gehweg und Markierung; ungültig = rot mit Grund.
- Einrasten: Knoten, Straßenmitte (T-Kreuzung), **Hilfslinien** (Verlängerung gerader Straßen),
  15°-Winkel und Richtung der Anschlussstraße, Längen in 8-m-Schritten; Shift erzwingt 15°.
- Am Mauszeiger: Länge, Radius, Steigung, neue Kreuzungen, Brückenlänge, „3 Häuser weichen“.
- Kreuzungen entstehen von selbst; Häuser/Bäume im Weg leuchten rot und verschwinden beim Bauen;
  über Wasser wird eine Brücke daraus; der Streifen unter der Straße wird geebnet.
- Häuser wachsen sofort an neuen Straßen (Viertel-Farbe bestimmt den Katalog).
- Ein Verlauf für alles (Cmd+Z / Cmd+Shift+Z).

Besser als Cities: Skylines (Vorschläge für die Godot-Umsetzung):
- **Probefahrt (F)**: Spielerauto genau dort absetzen, Esc zurück in den Bau-Modus, gleiche Szene.
- **Blöcke neu würfeln (N)** statt Häuser einzeln zu tauschen.
- **Kreuzungs-Klick**: Ampel/Zebrastreifen/Abbiegespuren je Kreuzung umschalten (wie „Node Controller“).
- **Vorlagen**: Kreisel, Platz mit Brunnen, Bahnhofsvorplatz als Stück zum Absetzen.
- **Höhen**: Bild-auf/ab hebt das Straßenende (Brücke, Rampe, Tunnel) in 4-m-Schritten.

## 5. Gebäude und Assets 1:1

- Im Bau-Modus stehen die **echten GLBs** (`BuildingAssets`, `GlbMeta` für Grundfläche/Höhe).
  Der Geist beim Setzen ist das echte Modell, halbtransparent; rot, wenn es nicht passt.
- Katalog im Dock mit den vorhandenen Vorschaubildern (`assets/textures/building_thumbs`, 140 Stück).
- Maus über Haus: Name, Datei, Größe (im Mockup schon so).
- Tempo: beim Bauen nur Fern-Stufe/Platzhalter für weit entfernte Blöcke; Budgets aus `MASTERPLAN.md` gelten.

## 6. Schneller, lokaler Neubau (Voraussetzung)

Ziel: **unter 50 ms** sichtbares Ergebnis je Aktion, ohne Ruckler.
- Netz in Kacheln (z. B. 128 m); eine Änderung baut nur die betroffenen Kacheln neu
  (Straßen-Mesh, Kreuzungen, Markierungen, Laternen, Häuser an der Front).
- Rechnen im `WorkerThreadPool`, Meshes im Haupt-Thread (Muster aus `build_pool.gd`, Tag
  `stand-vor-stadtfokus-2026-11-17`).
- **Erster Schritt ist eine Messung (Spike):** Wie lange braucht `StreetBuilder` heute für eine Kachel?

## 7. Gelände

Heute: Stadt 1 flach (`GroundHeight` = 0), Stadt 2 eine Formel im Code (`TerrainHeight`, Modell
`kronhoehe_v2`) mit Python-Zwilling. Das ist schwer zu formen und schwer zu beurteilen.

Vorschlag:
1. **Höhenkarte als Quelle** (16-Bit-PNG oder EXR; 8-Bit-PNG gibt Treppenstufen).
   `GroundHeight`-Unterklasse liest sie; alle Systeme fragen weiter nur `height_at()`.
2. **Formen im Bau-Modus** (Heben, Senken, Glätten, Ebnen; im Mockup testbar). Straßen schreiben ihren
   geebneten Streifen in die Höhenkarte (Logik aus `ConformedHeight`).
3. **Darstellung**: [Terrain3D](https://github.com/TokisanGames/Terrain3D) (MIT, GPU-Clipmap, Malen,
   Löcher für Tunnel). Laut Asset Library gibt es v1.1 für Godot 4.5; **ob es mit 4.7 läuft, ist nicht
   geprüft** → Spike. Alternative: eigenes grobes Gitter wie `TerrainMesh` mit Pixel-Stufen, passend
   zum Voxel-Look (die alten 435-ms-Ruckler kamen vom Kachel-Meshing im Haupt-Thread).
4. **Generatoren für die Rohform**, danach von Hand nachformen:
   - [Gaea](https://quadspinner.com/download) (Community Edition gratis, nur nicht-kommerziell,
     Export bis 1024×1024): Flusstäler, Erosion, Grate. Für ein Hobby-Projekt passend;
     bei späterem Verkauf Lizenz nötig.
   - World Machine (Basic gratis, nicht-kommerziell; Grenzen vor Nutzung prüfen).
   - Echte Landschaft als Vorlage: [Terraining](https://github.com/nonta1234/terraining-heightmap-generator)
     (Höhenkarte aus realem Gelände, für Cities: Skylines gebaut).

## 8. Generatoren für Straßennetze?

- [ProbableTrain City Generator](https://probabletrain.itch.io/city-generator): läuft im Browser,
  Straßen in drei Stufen, Export als SVG/PNG und Höhenkarte. Gut als **Ideen-Vorlage** oder zum
  Nachzeichnen; als Quelle taugt er nicht (keine Klassen, Kurvenradien, Gehwege).
- Watabou-Generatoren: mittelalterlich/fantastisch, passt nicht zum Neon-Stil.
- Empfehlung: kein fremder Generator als Quelle. Unser eigener (`tools/dev/strassennetz_vorlage.py`)
  wird ein Knopf „Gebiet generieren“ im Bau-Modus; danach formt man von Hand weiter.

## 9. Fahrplan (je Schritt ein Commit, Umsetzung als Worker-Auftrag)

| Schritt | Inhalt | Fertig, wenn |
|---|---|---|
| B0 Spike | Neubau-Zeit je Kachel messen; Terrain3D unter 4.7 laden | Zahlen in `FORTSCHRITT.md`, Entscheidung Terrain3D ja/nein |
| B1 Netz als Quelle | `street_net.json` + Bake der Overrides, Spiel liest es | Spiel sieht aus wie heute, Tests grün |
| B2 Bau-Kamera + Dock | Taste im Spiel öffnet den Bau-Modus; Draufsicht, Zoom, WASD; Dock-UI | Umschalten ohne Neuladen |
| B3 Straßenwerkzeug | Gerade/Kurve/Raster/Umbauen, Einrasten, Vorschau, Kachel-Neubau | Straße erscheint < 50 ms nach Klick |
| B4 Häuser | Viertel malen, Wachsen, Setzen mit echtem Geist, Abriss | gleiche Stadt nach Neustart |
| B5 Gelände | Höhenkarte, Pinsel, Straßen ebnen, Import 16-Bit-PNG | Kronhöhe als Höhenkarte nachgebaut |
| B6 Abschied Browser-Editor | Bepflanzung/Schilder/Spielorte in den Bau-Modus, `tools/strassen_editor` ins Archiv | nichts geht verloren |

## 10. Offene Entscheidungen (Mensch)

1. Bau-Modus im Spiel als Richtung? (Empfehlung: ja)
2. Browser-Editor bis B6 einfrieren (nur noch Fehler beheben)?
3. Gelände: Terrain3D (wenn B0 klappt) oder eigenes Pixel-Gitter?
4. Gaea-Lizenz: Projekt bleibt nicht-kommerziell?
