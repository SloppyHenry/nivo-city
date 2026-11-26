# Welteditor neu: Bau-Modus im Spiel

Stand 2026-11-26 (B0–B8 umgesetzt). Anlass (22.11.): Der Browser-Editor (heute `archiv/strassen_editor/`) fühlt sich behäbig, unsauber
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

### Ansicht: die echte 3D-Stadt, dazu der 2D-Plan (Entscheidung Mensch 22.11.)

Weil der Bau-Modus in derselben Szene läuft, sieht man beim Bauen **die Stadt so, wie sie wirklich
aussieht**: echte GLB-Gebäude, Straßen-Meshes, Licht, Neon, Nebel. Das ist der Weg von
Cities: Skylines: Man baut in der 3D-Ansicht, Werkzeuge zeigen Vorschauen direkt in der Welt
(Straße mit voller Breite, Zonenraster beidseits der Straße, Hilfslinien, Einrasten), und
**Info-Ansichten** färben die Welt nach einem Thema ein. Das 2D-Mockup bleibt die Vorlage für
Bedienung und Werkzeuge; in Godot wird es **nicht** nachgebaut, sondern gleich in 3D umgesetzt.

- **3D-Ansicht (Hauptansicht):** freie Schrägkamera wie `EditorCamera` aus dem Gebäude-Editor
  (verschieben, Mausrad 25–900 m Höhe, Q/E drehen), dazu weiches Fahren zu einem Ort. Gezeigt wird
  die echte Szene; Bürger:innen und Verkehr ruhen im Bau-Modus, das gibt Leistung frei.
- **Vorschauen in der Welt:** Die Straße beim Ziehen ist schon das echte Mesh (gleicher Baucode,
  nur die Kachel), halbtransparent; Häuser und Bäume, die weichen müssen, leuchten rot
  (Farbe je MultiMesh-Instanz); neue Häuser erscheinen als Geist an ihrem Platz; Kurvenradius,
  Länge und Steigung als Beschriftung am Zeiger.
- **Überlagerungen auf dem Boden:** Viertel-Raster, Pinselkreis, Hilfslinien, Höhenlinien als eine
  Überlagerungs-Textur im Boden-Shader (eine Karte für die ganze Welt, 16-m-Zellen ≈ 190 × 190 Pixel)
  statt vieler Decals.
- **Info-Ansichten** (Taste, wie Cities: Skylines): Viertel, Höhen, Wasser, Leistungsbudget je Kachel,
  später Verkehr. Umsetzung als globaler Shader-Parameter, der die Welt einfärbt.
- **2D-Plan (zusätzlich, Tab):** Draufsicht für Überblick und genaues Zeichnen über die ganze
  Karte, gezeichnet direkt aus den Netzdaten wie im Mockup (schnell, auch bei 3 km). Dieselben
  Werkzeuge wirken in beiden Ansichten; der Plan dient auch als Minikarte in der 3D-Ansicht.
- **Zeigen und Treffen:** Mausstrahl gegen die Höhenkarte (ohne Physik), Gebäude und Bäume über ein
  Raster-Verzeichnis statt tausender Kollisionskörper.
- **Pixel-Look:** Der Bau-Modus nutzt die normale Pixel-Darstellung; Beschriftungen und Raster liegen
  als UI darüber, damit sie scharf bleiben.
- **Ganze Karte in 3D:** Neontal ist ≈ 2,9 × 1,9 km; von oben sieht man mehr als die heutigen
  Sichtweiten (`ViewRanges`: Nah bis 420 m, Mittel bis 1 200 m, Licht bis 2 600 m). Für die hohe
  Bau-Kamera braucht es deshalb eine **Fernstufe je Kachel** (zusammengefasste Klötze mit
  Fensterlicht, HLOD). Das löst zugleich den offenen Punkt „E5: Übersicht über dem Draw-Call-Budget“.

## 3. Karten als Spielinhalt

- **Hauptmenü:** Spielen (Karte wählen) · Bauen (Karte wählen oder neu) · Einstellungen.
- **Neue Karte:** Name, Größe (1 / 2 / 3 km; 3 km entspricht Neontal), Gelände-Vorlage mit Vorschau,
  Startwert, Start „Leeres Land“, „Mit Hauptachsen“ oder „Neontal als Vorlage“ (im Mockup: Taste M).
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
- **Vorlagen:** Neontal heute (eben, Kanal), Flusstal, Küstenstadt, Hügelstadt, Bergkessel,
  Flussdelta (mit Vorschau). Jede Vorlage lässt sich auch unter eine bestehende Stadt legen.
- **Regler:** Relief, Rauheit, Fluss, Meer, **Stadtfläche** (ebener, bebaubarer Kern), Terrassen
  (Pixel-Stufen, passt zum Voxel-Look), Verwittern (einfache Erosion); **Würfeln** (`N`) = neuer Startwert.
- **Verhalten:** Straßen bleiben und ebnen sich neu ein, über neuem Wasser werden sie Brücken,
  Häuser im Wasser verschwinden. Alles mit Rückgängig.
- **Import/Export** einer 16-Bit-Höhenkarte für alle, die mit Gaea, Gullywash oder echten Daten arbeiten wollen.
- Danach von Hand nachformen (Pinsel).

Technik: Höhenkarte als Quelle (`GroundHeight`-Unterklasse liest sie, alle fragen weiter nur
`height_at()`); `TerrainHeight`/`kronhoehe_v2` wird eine Generator-Vorlage. Darstellung Terrain3D
oder eigenes Pixel-Gitter (Entscheidung nach Spike B0).

## 7. Die Ausgangskarte: das bestehende Neontal

**Entscheidung Mensch (22.11.):** Ausgangslage ist die **bestehende Karte**, und zwar die
**ganze** Karte mit Außengegenden (≈ 2,9 × 1,9 km); sie gibt die Größenordnung vor, gegebenenfalls
etwas kleiner. Kein Neubau von null.

Was Neontal heute ist (gemessen am Netz-Export des Browser-Editors, `netz.json`):
- **Kern** 904 × 904 m (`half_extent` 452), 8 Gebiete als Rechtecke, Kanal am Nordrand.
- **Außen** fünf Gegenden mit Umriss (Velahafen, Industrie Ost, Blechviertel, Brückenviertel,
  Südstadt) und die A1. Bebauter Bereich damit **≈ 2,9 × 1,9 km** (x −1000 … 1900, z −560 … 1550).
- 300 Knoten, 445 Kanten, 55 km Straße (42,7 km im 3-km-Ausschnitt; die drei Ausfahrten bis ±5 km
  enden am Rand), 12 Gleise, 11 Plätze. Gelände **flach**.

Im Mockup ist Neontal jetzt die Startkarte (3-km-Ausschnitt mit echtem Netz, Gebieten, Gleisen,
Plätzen und Parkwegen; erzeugt nach `mockup/bau_modus_neontal.js`). Die Häuser wachsen dort als
Platzhalter nach Viertel; im Spiel steht die echte Belegung. Die „Spielbereit?“-Prüfung findet
schon am echten Neontal etwas: ein GRID-Stück bei x −300, z 631 … 720 hängt nicht am Netz, dazu
32 Sackgassen. Das Leistungsbudget ist an Neontal geeicht (heute ≈ 75 %).

**Weiterentwickeln statt neu bauen:**
1. **Umwandeln** (B1): Neontal 1:1 ins Kartenformat, nichts ändert sich sichtbar.
2. **Gelände unterlegen:** eine Generator-Vorlage unter das bestehende Netz legen (im Mockup:
   Gelände → Generator, Vorlage wählen; Straßen ebnen sich ein, über Wasser werden sie Brücken).
   Vorschlag: Kern bleibt eben, sanfte Hänge zu Südstadt und Brückenviertel, Kanal und Vela als
   echtes Wasser, Hafenbecken am Velahafen.
3. **Rechtecke lockern:** Gebiete werden gemalte Viertel; Grenzen folgen Straßen, Wasser und Hängen.
4. **Kleiner, wo es nichts bringt:** leere Ränder und lange Ausfahrten kürzen; reicht die Leistung
   nicht, Außengegenden ausdünnen. Die Größenordnung bleibt die von heute.

**Kartengrößen für neue Karten:** 1 km, 2 km (Vorgabe), 3 km (wie Neontal). Budgets je Größe,
geeicht an Neontal; 3 km ist die Obergrenze.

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
Kacheln neu bauen (auch ihre Fernstufe); Rechnen im `WorkerThreadPool`, Meshes im Haupt-Thread (Muster aus `build_pool.gd`,
Tag `stand-vor-stadtfokus-2026-11-17`). Erst messen (Spike B0).

## 10. Fahrplan (je Schritt ein Commit, Umsetzung als Worker-Auftrag)

| Schritt | Inhalt | Fertig, wenn |
|---|---|---|
| B0 Spike | Neubau-Zeit je Kachel messen; Terrain3D unter 4.7 laden; ganze Karte von 900 m Höhe: Draw Calls und fps heute und mit Fern-Klötzen je Kachel | Zahlen in `FORTSCHRITT.md`, Entscheidung Terrain3D und Fernstufe |
| B1 Kartenformat | `user://karten/<name>/`, Netz als Quelle, Umwandlung der heutigen Stadt, Laden im Spiel | Spiel lädt „Neontal“ aus dem neuen Format, Tests grün |
| B2 Bau-Modus-Gerüst | Hauptmenü „Bauen“, 3D-Bau-Kamera (aus `EditorCamera`), 2D-Plan per Tab, Boden-Überlagerung, Dock, Verlauf, Bauen ↔ Spielen | Umschalten ohne Neuladen; ganze Karte flüssig von oben |
| B3 Straßen | Gerade/Kurve/Raster/Umbauen, Einrasten, Vorschau als echtes Mesh in 3D, Kachel-Neubau | Straße erscheint < 50 ms nach Klick |
| B4 Häuser und Grün | Viertel, Wachsen, Setzen, Abriss; Grün mit Dichte, Vielfalt, Einzeln | gleiche Karte nach Neustart |
| B5 Gelände | Höhenkarte, Pinsel, Generator, Import/Export | Generator-Karte ist spielbar |
| B6 Karten-Komfort | Neu-Dialog, Autosave, „Spielbereit?“, Leistungsbudget, Vorschaubild | fremde Karte lädt sicher |
| B7 Neontal weiter | Gelände unterlegen, Gebiete lockern, Ränder kürzen (Abschnitt 7), im Bau-Modus | Mensch nimmt die Karte ab |
| B8 Abschied Browser-Editor | Rest übernehmen, `tools/strassen_editor` ins Archiv | nichts geht verloren |

**Stand B8 (26.11.):** erledigt. Übernommen: Wege und Auffahrten zeichnen, Knoten verschieben,
einzelne Modelle/Möbel/Deko mit Einrasten am Gehweg. Browser-Editor liegt in
`archiv/strassen_editor/`; Zuordnung aller Funktionen in `docs/B8_INVENTUR.md`. Offen gebliebene
Wünsche stehen in `OFFENE_PUNKTE.md` unter „Bau-Modus: Rest aus dem Browser-Editor“.

## 11. Offene Entscheidungen (Mensch)

Geklärt am 22.11.: ganze Karte als Maßstab (Abschnitt 7); 3D-Bauansicht plus 2D-Plan (Abschnitt 2).

1. Erledigt mit B8: Der Browser-Editor ist archiviert.
2. Gelände-Darstellung: Terrain3D (wenn B0 klappt) oder eigenes Pixel-Gitter?
3. Ausgangskarte: welche Schritte aus Abschnitt 7 (Gelände unterlegen, Rechtecke lockern, Ränder kürzen)?
4. Fremde Programme (Gaea) nur für uns intern, im Spiel nur der eigene Generator?
