# Kölner Dom in Neontal

Branch `claude/restliche-assets-29cc67`. Der Dom (`koeln_kirchen/koelner_dom`, unverändert,
1,7 Mio. Dreiecke) steht jetzt in der Hauptkarte `resources/karten/neontal/karte.json` –
wie in Köln direkt neben dem Hauptbahnhof, östlich der Bahnhofsgleise.

## Was geändert wurde (nur Kartendaten, keine neue Logik)

| Kartenteil | Inhalt |
|---|---|
| `knoten` | 4 neue Knoten: (308, 465), (200, 465), (200, 545), (308, 545) |
| `segmente` | U-Straße aus drei GRID-Straßen: „Domgasse Nord“, „Am Dom“ (Kopfseite), „Domgasse Süd“. Beide Schenkel münden als T-Kreuzung in die Gartenallee (x = 308). |
| `plaetze` | runder Platz „Domplatte“ (Radius 40 m) im Inneren des U, damit dort keine Häuser entstehen und der Blick auf den Dom frei bleibt (nur in den Ecken des U stehen noch Häuser) |
| `gebaeude.gesetzt` | Dom bei (114, 505), `rot` 180: die Westfassade mit den Türmen schaut nach Osten in das U |

Straßen, Kreuzungen, Verkehr und Wege entstehen über den bestehenden Weg
Karte → `MapPlan` → `StreetGraph` → Rust-Verkehr/Fußgänger. Bestehende Straßen sind unverändert
(nur Ergänzungen in `karte.json`). Neuer Test `test_map_neontal.gd::test_dom_u_street`: die vier
Ecken sind Knoten im Straßengraphen, die Schenkel sind an die Gartenallee angeschlossen
(Grad 3), die Kopfseite hat Grad 2, der Dom ist als gesetztes Gebäude in der Karte.

## Leistung (160 Bürger, 60 Autos, VSync aus, 1280 × 720, Mittel über 240 Frames)

Gemessen mit `tools/dev/bilder/koelner_dom_shot.gd` (gleiche Einstellungen wie
`perf_driver.gd raw pop:160:60`), vorher = Karte ohne Dom/U-Straße, gleiche Kamerapositionen.
Die macOS-Messung ist bei 60 fps gedeckelt.

| Ansicht | vorher fps | nachher fps | Draw Calls vorher → nachher | Primitive vorher → nachher |
|---|---|---|---|---|
| Straße im U, Blick auf den Dom | 60,0 | **44–49** | 2031 → 2317 | 3,5 Mio. → 5,5 Mio. |
| Nah an der Kopfseite | 59,8 | **43–52** | 1584 → 1660 | 2,8 Mio. → 4,7 Mio. |
| Von oben (~190 m) | 60,0 | **49–52** | 2148 → 2316 | 2,3 Mio. → 4,3 Mio. |
| Schräg (~230 m, Dom schon Fernstufe) | 55,1 | 59,9 | 3540 → 3772 | 4,4 Mio. → 4,6 Mio. |
| Dom hinter der Kamera | 55,5 | 60,0 | 1823 → 2105 | 3,0 Mio. → 3,7 Mio. |
| `perf_driver.gd raw pop:160:60` (Startansicht) | 60,0 / 865 Calls | 58,4 / 785 Calls | | |

Ergebnis: Der Dom kostet nur ~100–300 Draw Calls, aber rund **1,9 Mio. Dreiecke** pro Frame,
sobald er in der Nahstufe sichtbar ist. Dann liegt die Bildrate bei 44–52 fps, also **unter dem
Ziel von 55 fps**. Ohne Dom im Bild ist kein Unterschied messbar. (Spannen = mehrere Läufe.)

`tests/data/sim_reference.json` wurde mit `tools/dev/messung/sim_reference.gd` neu erzeugt,
weil sich das Straßennetz absichtlich geändert hat.

## Bekannte Punkte

- **Dreiecke**: Für ≥ 55 fps braucht der Dom eine leichtere Nahstufe aus Blender
  (Ziel etwa 200–300 k Dreiecke). Hier absichtlich „so wie er ist“ eingebaut.
- **Fernstufe**: Das GLB hat kein `lod_json.fern_ab_m`, also gilt der Standard von 220 m.
  Danach zeigt das Spiel die Fernstufe – beim Dom ein großer, dunkler Quader
  (siehe `dom_schraeg.png`). Für ein Wahrzeichen, das man von weit sieht, sollte der
  Blender-Export eine echte Fern-Mesh (`*_fern`) und ein größeres `fern_ab_m` mitliefern.
- Die Domplatte ist ein normaler Platz der Karte (kein eigener Bodenbelag).

## Bilder

`docs/screenshots/koelner_dom/`: `dom_strasse.png` (vom U aus), `dom_strasse_nah.png`,
`dom_oben.png` (von oben), `dom_schraeg.png` (Fernstufe), `vorher_strasse.png` (gleiche
Kamera ohne Dom).

## Selbst ausprobieren

Spiel starten:

```bash
godot --path .
```

„Neues Spiel“ → Karte Neontal. Weg zum Dom: vom Start zum Hauptbahnhof (großes Bahnhofsgebäude
im Bahnhofsviertel, südlich der Mitte), dann östlich an den Gleisen vorbei bis zur
Gartenallee; die Domgasse zweigt nach Westen ab. Der Dom ist mit 157 m von weitem zu sehen.

Eine Teleport-Funktion oder einen Startpunkt-Befehl gibt es im normalen Spiel noch nicht
(`spieler_start` der Karte wirkt nur im Baumodus; geprüft: im Spiel ändert er die Startposition nicht).
