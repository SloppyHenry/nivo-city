# Straßennetz-Vorlage Neontal-Mitte (Entwurf 1)

**Status:** abgenommen (2026-11-17). Phase S1 von `docs/AUFTRAG_STADT.en.md` darf starten.
**Bild:** [`referenz/strassennetz_vorlage.svg`](referenz/strassennetz_vorlage.svg) (1 Einheit = 1 m, Norden oben).
**Erzeugt mit:** `python3 -I tools/dev/karten/strassennetz_vorlage.py .` Die Koordinaten im Skript sind die Quelle; Änderungen dort machen, Bild neu erzeugen.

## Warum

Heute ist die ganze Stadt ein Schachbrett: 17 × 17 Straßen im Abstand von 44 m. Die Zonen liegen als Ringe darüber (Kern, Vorstadt, „Land“). Das hat drei Folgen:
- überall dasselbe Muster
- eine starre Vorstadt auf einem 12-m-Punktraster
- Felder und Windräder innerhalb der Stadtfläche

Neue Reihenfolge:

1. **Außen leeren.** Alles außerhalb der Stadt wird ausgeschaltet: Gelände, Regionsstraßen, Landschaft, Dörfer. Ebenso alle Land-, Industrie- und Wasser-Zonen innerhalb von ±452 m. Windräder gehören später ins Gelände, nicht in die Stadt.
2. **Straßennetz** nach dieser Vorlage bauen und abnehmen.
3. Erst danach **Blöcke**: Die Flächen zwischen den Straßen (Maschen) werden zu Grundstücken. Dann **Gebiete und Gebäude** je Gebiet.

## Straßenklassen

| Klasse | Fahrbahn | Gehweg | Markierung | Ampeln | Beispiel |
|---|---|---|---|---|---|
| Hauptachse | 2 × 2 Spuren (16 m) | 8 m | durchgehend, Mittelinsel an Plätzen | ja | Broadway |
| Boulevard | 2 × 2 Spuren + 6 m Mittelallee | 5 m | durchgehend | ja | Kulturmeile, Zentralallee |
| Sammelstraße | 2 Spuren (9 m) | 3 m | gestrichelt | an Hauptachsen | Uferstraße, Gartenallee, Laternengasse |
| Rasterstraße | 2 Spuren (8 m) | 3 m | wie heute | wie heute | Türmeviertel |
| Wohnstraße | 6 m, eine Fläche | keiner oder 1,5 m | keine | nein, Vorfahrt rechts | Vorstadt-Schleifen |
| Gasse | 4–5 m | Mischfläche | keine | nein | Altstadt |
| Parkweg | 3 m, nur Fußgänger | – | Leuchtlinie an beiden Rändern (cyan) | – | Stadtpark |
| Schotterweg | 3,5 m, kein Bordstein | – | Leuchtsteine alle 2 m an beiden Rändern (violett) | – | Parkrand, später Felder |
| Autobahn | 2 × 2 Spuren à 3,75 m + 2 m Mittelstreifen + je 3,5 m Standstreifen (24 m) | – | Spurtrennung gestrichelt, Randlinien, grüner Mittelstreifen | nie | A1 Kronbahn |
| Rampe | 8 m, zwei Spuren | – | gestrichelt | nein | Anschlussstellen der A1 |
| Waldweg | 2 m, max. 25 % Steigung | – | Leuchtpilze alle 5 m neben dem Weg, abwechselnd links/rechts (mint) | – | Wäldchen im Park, später Wald |

Wendehammer: Radius 11 m. Kurven der Wohnstraßen haben mindestens 20 m Radius.

## Netz je Gebiet

| Gebiet | Fläche (x, z in m) | Muster |
|---|---|---|
| Kanal + Uferstraße | z −452 … −428 | Kanal wie heute; Uferstraße (Sammelstraße) bei z = −428 über die ganze Breite |
| Kulturmeile | x −452 … 220, z −428 … −308 | Boulevard bei z = −352; Querstraßen nur alle 88 m; lange Blöcke für Oper, Museen usw. |
| Türmeviertel | x −220 … 220, z −308 … 176 | Raster 44 m wie heute. Ein Superblock 44 … 132 / 44 … 132 (Straßenstücke x = 88 und z = 88 entfallen) |
| Zentralallee | x = 0, z −428 … 282 | Boulevard vom Kanal über Rathausplatz und Neonplatz bis zum Bahnhofsplatz |
| Altstadt | x −452 … −220, z −308 … 176 | gewachsen: Sternplatz (Marktplatz) bei (−300, −60). Laternengasse als geschwungene Sammelstraße N–S, Hafengasse nach Westen, Gassen dazwischen. Kein Raster. |
| Werkviertel | x 220 … 452, z −428 … 176 | Großblöcke 88 m (Straßen nur auf jeder zweiten Rasterlinie); Passstraße kommt von NO an (352, −352) |
| Bahnhofsviertel | x −176 … 132, z 176 … 452 | Fächer: zwei Sammelstraßen vom Bahnhofsplatz (0, 282) schräg nach NW und NO; Hbf 120 × 52 m; Gleise nach Süden |
| Stadtpark | x −452 … −176, z 176 … 452 | keine Autos; Wege um einen See; der Broadway endet am Parktor |
| Vorstadt | x 132 … 452, z 176 … 452 | eine gerade Sammelstraße (Gartenallee, x = 308), daran Schleifen (Bogenweg, Ahornschleife, Birkenring) und Wendehämmer; Stil wie das Luftbild der Vorstadt (Häuser zur Straße gedreht, viele Bäume) |

## Broadway

- Gerade **x = −z/2 + 11**, vom Kanal (237, −440) bis zum Parktor (−165, 352), rund 890 m lang. Über eine Brücke am Kanal schließt die Nordbrücke an.
- Die Konstante 11 sorgt dafür, dass der Broadway keine bestehende Rasterkreuzung trifft. Es gibt also nur Viererkreuzungen, keine Sechser.
- An vier Stellen entstehen aus den spitzen Zwickeln **Plätze**: Opernplatz (× Kulturmeile), Lichterplatz (× x = 88), Neonplatz (× Zentralallee), Parktor.
- **Regel an jeder Querung:** Eine Rasterstraße kreuzt mit Ampel oder endet am Platz (dann Fußgängerfläche). Vorschlag: An den vier Plätzen enden die Rasterstraßen, sonst kreuzen sie.
- Blöcke, die der Broadway anschneidet: Die übrig bleibenden Dreiecke werden Platz, Kiosk oder Grün. Gebäude stehen nur auf den rechteckigen Resten (Treppenkante zum Broadway).

## Anschlüsse nach außen (für später)

| Anschluss | Stelle am Rand |
|---|---|
| Nordbrücke | Broadway-Brücke (237, −452) |
| Passstraße | Werkviertel NO, (452, −400) |
| Velahafen | Hafengasse (−452, −20) |
| Industrie Ost | z = 0, Ostrand |
| Südstraße | x = −88, Südrand |
| Gartenstadt | Gartenallee x = 308, Südrand |

Solange außen alles aus ist, enden diese Straßen am Rand.

## Was das technisch heißt (Einschätzung, noch kein Plan)

- `RoadNetwork` kennt nur zwei Listen von Rasterlinien (`road_lines_x/z`) und Rechteck-Grundstücke. Für Broadway, Gassen und Schleifen braucht es einen **allgemeinen Straßengraphen**: Knoten = Kreuzungen, Kanten = Polylinien mit Klasse. Die Vorlage wird als Datei geladen (z. B. `resources/city/strassennetz.json`).
- Kurven darstellen: `RoadRibbon` / `RoadPath` aus der Region können Bänder entlang von Polylinien bauen. Das ist wiederverwendbar.
- Ampeln, KI-Autos und Bürger:innen hängen heute am Raster (`RoadGraph`, `TrafficLayout`, `SidewalkGraph`). Vorschlag: erst nur das Raster plus Broadway mit Verkehr, Wohnstraßen und Gassen anfangs ohne KI-Autos.
- Häuser entlang von Kurven brauchen eine Drehung. `BuildingSpec` hat heute nur ein achsparalleles Rechteck.

## Gefundener Darstellungsfehler (Grund für „Straßen fehlerhaft“)

`RuralProps` legt je Chunk eine Grasplatte `RuralGround` über das ganze Chunk-Rechteck, 0,32 m hoch. Das Rechteck reicht von Straßenmitte zu Straßenmitte. Zusammengelegte Chunks spannen bis über 500 m (z. B. `Zone_5_21`: x −352 … −308, z −264 … 264). Fahrbahn (0 m) und Gehweg (0,18 m) liegen darunter, Asphalt und Markierungen verschwinden unter einer hellen Fläche.

Geprüft: Mit ausgeblendetem `RuralGround` sind die Straßen wieder korrekt. Das Ausräumen der Land-Zonen (Schritt 1) behebt den Fehler mit. Park- und Industrieboden prüfen, sie bauen ähnlich.

## Entscheidungen

1. ~~Außen per Schalter oder Code löschen?~~ Entschieden 2026-11-17: Code gelöscht (Commit `463dc75`).
2. ~~Broadway-Richtung?~~ Entschieden 2026-11-17: wie gezeichnet (NO → SW, vom Kanal zum Park).
3. ~~Größe der Vorstadt?~~ Entschieden 2026-11-17: SO-Ecke wie gezeichnet (320 × 276 m), Stadtfläche bleibt 904 m.
