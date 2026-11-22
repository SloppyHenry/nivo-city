# Welteditor neu: Bau-Modus im Spiel

Stand 2026-11-22. Anlass: Der Browser-Editor (`tools/strassen_editor/`) fühlt sich behäbig, unsauber
und unintuitiv an; Gebäude und Assets sieht man nicht so, wie sie im Spiel stehen; das Gelände gefällt nicht.

**Entscheidung Mensch (22.11.):** Der Editor wird ein **Hauptwerkzeug im Spiel**. Spieler:innen erstellen
dort eigene Karten und bespielen sie danach. Damit ist er kein Entwickler-Werkzeug mehr, sondern ein
Spielmodus mit denselben Ansprüchen an Bedienung, Tempo und Stabilität wie das Fahren.

Mockup zum Ausprobieren: `mockup/bau_modus.html` (Server `mockup` aus `.claude/launch.json`,
dann `http://127.0.0.1:8765/mockup/bau_modus.html`). Es ist eine Browser-Attrappe für die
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
| Browser-Editor weiterbauen | vorhanden, schnelle UI | Spieler:innen haben keinen Browser-Server; Nachbau, Wartezeiten bleiben |
| Godot-**Editor**-Plugin (`@tool`, `EditorPlugin`) | echte Szene im Godot-Editor | Im ausgelieferten Spiel nicht vorhanden → für das neue Ziel ausgeschlossen |
| **Bau-Modus im Spiel** (gesetzt) | gleiche Szene, gleiche Meshes, gleiches Licht; „Bauen ↔ Spielen“ per Taste; ein Code-Pfad | UI in Godot bauen; Neubau muss schnell und lokal werden |

Mit „Karten erstellen und bespielen“ ist der Bau-Modus im Spiel der einzige Weg.

## 3. Karten als Spielinhalt

- **Hauptmenü:** Spielen (Karte wählen) · Bauen (Karte wählen oder neu) · Einstellungen.
- **Neue Karte:** Name, Größe (klein/mittel/groß), Gelände-Vorlage mit Vorschau, Startwert,
  Start „Leeres Land“, „Mit Hauptachsen“ oder „Beispielstadt“ (im Mockup: Taste M).
- **Ablage:** `user://karten/<name>/` mit `karte.json` (Netz, Gebäude, Pflanzen, Orte, Einstellungen),
  `hoehe.png` (16 Bit), `viertel.png`, `vorschau.png`. **Nur Daten, kein Code**, damit fremde Karten
  gefahrlos geladen werden können. Versionsnummer im Format, Umwandler für alte Stände.
- **Autosave** alle paar Minuten und beim Wechsel zum Spielen; Versionen zum Zurückspringen.
- **„Spielbereit?“ vor dem Spielen** (im Mockup „▶ Spielen“): Netz zusammenhängend, Sackgassen,
  genug Häuser, Spielerstart, **Leistungsbudget in %** (Gebäude, Pflanzen, Lichter gegen die
  Budgets aus `MASTERPLAN.md`). Harte Fehler blockieren, Warnungen nicht.
- **Teilen** als eine Datei (Zip), später Werkstatt/Liste im Spiel.
- **Gamepad-Bedienung** von Anfang an mitdenken (Radialmenü für Werkzeuge, Cursor mit Einrasten).

## 4. Datenmodell: das Netz ist die Quelle

- Knoten (id, x, z, Höhe) und Segmente (id, a, b, Kontrollpunkt der Bézier-Kurve oder gerade, Typ,
  Einbahn, Brücke/Tunnel). Keine Override-Liste mehr.
- Die heutige Stadt wird einmal umgewandelt (Generator-Plan + 119 Overrides → Netz) und ist dann
  die mitgelieferte „Beispielstadt“.
- Gebäude: Viertel-Karte + Liste gesetzter/entfernter Häuser. Wachsen = `BuildingFiller` an der
  Straßenfront, mit Startwert, also reproduzierbar.

## 5. Werkzeuge (Stand Mockup)

**Straßen wie Cities: Skylines:** Gerade (verkettet), Kurve (Start · Richtung · Ende, nächste Kurve
tangential), Raster, Umbauen. Vorschau in voller Breite, Einrasten an Knoten, Straßen, Hilfslinien,
15°-Winkeln und 8-m-Längen. Am Mauszeiger: Länge, Radius, Steigung, neue Kreuzungen, Brückenlänge,
weichende Häuser. Kreuzungen entstehen von selbst, über Wasser Brücken, Streifen wird geebnet.

**Viertel und Häuser:** Viertel malen, Häuser wachsen; `N` würfelt einen Block neu; einzelne Häuser
aus dem Katalog setzen (rasten an der Straße ein, `E` dreht, `Alt` frei); Maus über Haus zeigt das echte Modell.

**Grün (neu):**
- **Einzeln** (`1`): eine Pflanze setzen, wie ein Haus; Geist rot, wenn kein Platz.
- **Pinsel** (`2`): füllt bis zur eingestellten **Dichte** auf (0,1–4 Pflanzen je 100 m²), nie dichter;
  mehrfaches Überstreichen macht es nicht voller.
- **Vielfalt** (0–100): 0 = nur die Hauptart in gleicher Größe; 100 = alle gewählten Arten gleich oft,
  Größe ±35 %. Arten per Shift+Klick zur Mischung hinzufügen.
- **Mischungen** als Vorlage: Park, Wald, Neon-Garten, Wiese (setzen Arten, Dichte und Vielfalt).
- **Entfernen** (`3` oder Shift+Ziehen). Bäume, Büsche und Blumen aus den echten Modellen.

**Gelände:** Heben, Senken, Glätten, Ebnen, dazu der **Generator** (`5`, siehe 6). Abriss räumt alles.

## 6. Gelände-Generator

### Gibt es so etwas schon?

Ja, als eigenständige Programme oder Godot-Erweiterungen:

| Werkzeug | Art | Für uns |
|---|---|---|
| [Gaea](https://quadspinner.com/download) | Desktop, Knoten-Graph, Erosion | Sehr gute Rohformen; Community Edition nur nicht-kommerziell, Export bis 1024² |
| World Machine | Desktop, Erosion | ähnlich; Basic-Grenzen vor Nutzung prüfen |
| [Gullywash](https://arcade.pirillo.com/gullywash.html) | Browser, Malen + Erosion, 16-Bit-PNG 1024² | schnell zum Ausprobieren; Stand nicht unabhängig geprüft |
| [Heightmapper (Tangram)](https://github.com/tangrams/heightmapper) / [Terraining](https://github.com/nonta1234/terraining-heightmap-generator) | echte Landschaft als Höhenkarte | gute Vorlagen für glaubwürdige Täler und Küsten |
| [HTerrain](https://github.com/Zylann/godot_heightmap_plugin) (Godot 4.1+, MIT) | Godot-Plugin mit Generator- und Erosions-Werkzeug | nur im Godot-**Editor**, nicht im Spiel |
| [Terrain3D](https://github.com/TokisanGames/Terrain3D) (MIT) | Godot-Gelände mit Malen, Löchern, LOD | Darstellung; Godot 4.7 ungeprüft |

### Empfehlung: eigener Generator im Bau-Modus

Weil Spieler:innen Karten im Spiel bauen, darf kein fremdes Programm Pflicht sein. Ein kleiner,
eigener Generator reicht und kennt die Stadt (Mockup: Gelände → Generator):
- **Vorlagen:** Flusstal, Küstenstadt, Hügelstadt, Bergkessel, Flussdelta (mit Vorschau).
- **Regler:** Relief, Rauheit, Fluss, Meer, **Stadtfläche** (ebener, bebaubarer Kern), Terrassen
  (Pixel-Stufen, passt zum Voxel-Look), Verwittern (einfache Erosion); **Würfeln** (`N`) = neuer Startwert.
- **Verhalten:** Straßen bleiben und ebnen sich neu ein, über neuem Wasser werden sie Brücken,
  Häuser im Wasser verschwinden. Alles mit Rückgängig.
- **Import/Export** einer 16-Bit-Höhenkarte für alle, die mit Gaea, Gullywash oder echten Daten arbeiten wollen.
- Danach von Hand nachformen (Pinsel).

Technik: Höhenkarte als Quelle (`GroundHeight`-Unterklasse liest sie, alle fragen weiter nur
`height_at()`); `TerrainHeight`/`kronhoehe_v2` wird eine Generator-Vorlage. Darstellung Terrain3D
oder eigenes Pixel-Gitter (Entscheidung nach Spike B0).

## 7. Die Ausgangskarte

Heute: 904 × 904 m, **flach**, 13 rechteckige Gebiete (`areas` als Rechtecke), ein Kanal, der Fluss
liegt außerhalb. Das liest sich wie ein Bebauungsplan, nicht wie ein Ort; darum wirkt sie künstlich,
egal wie gut einzelne Häuser sind.

Vorschlag: **erst die Landschaft, dann die Stadt**, so wie echte Städte entstehen.
1. **Gelände zuerst** (Flusstal-Vorlage, von Hand nachformen): Fluss mit einer großen Schleife durch
   die Karte, flache Aue in der Mitte, ein Hügel im Nordosten, Hang im Süden, Hafenbecken flussabwärts.
2. **Viertel folgen dem Gelände:** Altstadt in der Flussschleife (krumme Gassen, Brücken), Türme auf
   der flachen Aue, Werkviertel und Bahnhof flussabwärts an Gleis und Hafen, Villen und Park am Hügel,
   Vorstadt-Schleifen am Südhang.
3. **Straßen folgen der Landschaft:** Uferstraßen, Brücken als Engstellen (gut zum Fahren),
   Serpentinen am Hügel, Raster nur auf der Ebene, Boulevard als Sichtachse auf ein Wahrzeichen.
4. **Gebaut mit dem neuen Bau-Modus selbst** – die Beispielstadt ist die erste Spielerkarte und
   prüft so das Werkzeug. Sie wird als „Neontal“ mitgeliefert.

## 8. Was noch in den Editor gehört

**Muss für die erste Spielversion (Kern)**
- Karten verwalten: neu, speichern, laden, Autosave, Vorschaubild, „Spielbereit?“, Leistungsbudget.
- Spielerstart und Garagen setzen; Bauen ↔ Spielen auf Knopfdruck.
- Auswahl, Verschieben, Kopieren, Drehen von allem (wie „Move It“); Mehrfachauswahl mit Rechteck.
- Ein Verlauf für alles, Tastenkürzel, Gamepad, kurze Einführung beim ersten Start, Kontexthinweise.
- Info-Ansichten: Verkehr/Erreichbarkeit, Leistung (Heatmap: wo wird es zu voll), Viertel, Höhen.

**Straßen und Verkehr**
- Einbahnstraßen, Spurenzahl, Abbiegespuren; Kreisel; Höhen setzen (Brücke, Rampe, Tunnel, `Bild↑/↓`).
- **Kreuzungs-Editor:** Ampel ja/nein, Zebrastreifen je Arm, Vorfahrt, Abbiegeverbote.
- Parkplätze und Parkstreifen, Haltestellen, Bus-/Tram-Linien, Gleise und Bahnhöfe, Fußwege, Treppen, Plätze.
- Verkehrsdichte und Fußgängerdichte je Viertel.

**Wasser und Gelände**
- Fluss, See, Kanal malen (mit Fließrichtung), Ufer als Kaimauer oder Böschung, Strand.
- Generator (Abschnitt 6), Import/Export Höhenkarte, Pinsel mit Glätten und Ebnen auf Straßenhöhe.

**Gebäude und Charakter**
- Viertel-Regler: Dichte, Höhe (min/max), Alter, Neon-Anteil; Wahrzeichen setzen.
- Je Haus: Variante, Fassadenfarbe aus `NeonPalette`, Dachschild, Leuchtreklame mit eigenem Text.
- Vorlagen/Stempel: eigene Blöcke speichern und wieder absetzen; Spiegeln.

**Licht und Stimmung**
- Uhrzeit, Wetter (Regen, Nebel), Mondlicht; Straßenlicht-Stil je Viertel (warm, kalt, Natrium).
- Werbetafeln und Lauflichter platzieren; Farbschema der Karte als Variante der Palette.
- Musik/Atmo je Viertel.

**Spielinhalte**
- Zielpunkte, Checkpoints, Rennstrecken, Lieferaufträge, Sammelobjekte (später Missions-Editor).
- Kamerafahrten (z. B. für das Hauptmenü der Karte), Fotopunkte.

**Später**
- Karten teilen und herunterladen im Spiel, Bewertungen.
- Zufallsstadt: Generator für Gelände **und** Netz als Startpunkt („Überrasch mich“).

## 9. Schneller, lokaler Neubau (Voraussetzung)

Ziel **unter 50 ms** sichtbares Ergebnis je Aktion: Netz in Kacheln (z. B. 128 m), nur betroffene
Kacheln neu bauen; Rechnen im `WorkerThreadPool`, Meshes im Haupt-Thread (Muster aus `build_pool.gd`,
Tag `stand-vor-stadtfokus-2026-11-17`). Erst messen (Spike B0).

## 10. Fahrplan (je Schritt ein Commit, Umsetzung als Worker-Auftrag)

| Schritt | Inhalt | Fertig, wenn |
|---|---|---|
| B0 Spike | Neubau-Zeit je Kachel messen; Terrain3D unter 4.7 laden | Zahlen in `FORTSCHRITT.md`, Entscheidung Terrain3D ja/nein |
| B1 Kartenformat | `user://karten/<name>/`, Netz als Quelle, Umwandlung der heutigen Stadt, Laden im Spiel | Spiel lädt „Neontal“ aus dem neuen Format, Tests grün |
| B2 Bau-Modus-Gerüst | Hauptmenü „Bauen“, Bau-Kamera, Dock, Verlauf, Bauen ↔ Spielen | Umschalten ohne Neuladen |
| B3 Straßen | Gerade/Kurve/Raster/Umbauen, Einrasten, Vorschau, Kachel-Neubau | Straße erscheint < 50 ms nach Klick |
| B4 Häuser und Grün | Viertel, Wachsen, Setzen, Abriss; Grün mit Dichte, Vielfalt, Einzeln | gleiche Karte nach Neustart |
| B5 Gelände | Höhenkarte, Pinsel, Generator, Import/Export | Generator-Karte ist spielbar |
| B6 Karten-Komfort | Neu-Dialog, Autosave, „Spielbereit?“, Leistungsbudget, Vorschaubild | fremde Karte lädt sicher |
| B7 Neontal neu | Ausgangskarte nach Abschnitt 7 im Bau-Modus bauen | Mensch nimmt die Karte ab |
| B8 Abschied Browser-Editor | Rest übernehmen, `tools/strassen_editor` ins Archiv | nichts geht verloren |

## 11. Offene Entscheidungen (Mensch)

1. Browser-Editor bis B8 einfrieren (nur noch Fehler beheben)?
2. Gelände-Darstellung: Terrain3D (wenn B0 klappt) oder eigenes Pixel-Gitter?
3. Kartengrößen: welche Stufen (z. B. 0,6 / 1,2 / 2 km)? Beeinflusst Budgets.
4. Ausgangskarte: Vorschlag aus Abschnitt 7 so übernehmen?
5. Fremde Programme (Gaea) nur für uns intern, im Spiel nur der eigene Generator?
