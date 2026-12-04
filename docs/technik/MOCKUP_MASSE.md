# Maße und Regeln aus dem Mockup

Aus dem früheren Browser-Mockup (`mockup/index.html`, nur noch in der Git-Historie) extrahiert (Three.js). Einheiten in Metern bzw. Sekunden. Diese Werte sind die Referenz für die Phasen 2–9; Abweichungen werden hier begründet.

## Rendering und Kamera

- Kamera: FOV 48, near 0.5, far 400, Start (42, 58, 52), Orbit-Ziel (0, 3, 0), Auto-Rotation 0.35, max. Polarwinkel 0.47·π, Abstand 6–130, Dämpfung an
- Nebel: exponentiell, Dichte = Regler × 0.021 (Standard 0.4 → 0.0084)
- Bloom: Stärke 0.8, Radius 0.35, Schwelle 0.72; Tonemapping ACES, Belichtung 0.9
- Godot-Glow ist kein UnrealBloom: es hat keinen Radius. `NightEnvironment` bildet den Blur über die Stufen 1–6 von `GLOW_LEVELS` (`1.0, 0.7, 0.45, 0.3, 0.2`) und setzt `GLOW_BLOOM` auf 0,35; die Schwelle ist 0,55 statt 0,72 und die Stärke 1,0 statt 0,8, weil Godots Glow pro Pixel schwächer leuchtet. Godot mischt den Glow standardmäßig als „Mix“ – `GLOW_BLEND_MODE` ist additiv wie der Bloom-Pass des Mockups.
- Abweichung: Godot legt den Glow vor die Tonemap, das Mockup legt seinen Bloom danach aufs Bild. Godots ACES drückt die Halos unter 1,0, sie bleiben unter der Glow-Schwelle des Berichts; das Mockup schneidet sie zu weiß ab. Die hellen Kerle (Leuchtköpfe, Neonkanten, Schildrand, Markierungen) sind deshalb heller als im Mockup. Der Glow-Anteil bleibt in der Übersicht, der Straße und der Skyline unter dem Mockup; ein breiterer Belag (`GLOW_BLOOM`) hellt das ganze Bild mehr auf, als der Zielkorridor erlaubt.
- Nebelfarbe im Mockup `#1a0b33`; `NeonPalette.FOG` ist seit Phase 10.B dasselbe.
- Himmel `#07040f`; Mond (Ikosaeder r = 6) bei (−120, 95, −160) in `MOON` × 1.4, ohne Nebel
- Hemisphärenlicht oben `#4a3a90`, unten `#0a0614`, 0.55; Ambient `AMBIENT` 0.35
- Godot hat kein Hemisphärenlicht: `NightEnvironment` mischt den Himmelanteil `AMBIENT_SKY` × 0,55 und die Füllfarbe `AMBIENT` × 0,35 zu einer Umgebungsfarbe (Energie 1). Der untere Anteil `#0a0614` fehlt, weil Godot nur eine Farbe kennt; der Boden ist deshalb etwas dunkler als im Mockup.
- Sterne: 500 Punkte auf Radius 260, Höhenwinkel 0.08–1.2 rad

## Straße (eine Kreuzung im Mockup, im Spiel ein Raster aus `CityConfig`)

- Halbe Fahrbahnbreite R = 4 (2 Spuren à 4 m), Gehweg S = 3, Bordstein 0.18 hoch (Kante 0.20 × 0.18)
- Überweg-Mitte C = R + 1.5 = 5.5 vom Kreuzungsmittelpunkt; Haltelinie STOP = R + 3 = 7
- Doppelte gelbe Mittellinie: 2 × 0.1 breit, Versatz ±0.13; weiße Randlinien 0.12 breit bei ±3.65
- Überwegstreifen 0.5 × 2.4, Abstand 1.0
- Markierungen sind im Mockup unbeleuchtete Flächen mit × 0,55 (Weiß) und × 0,7 (Gelb). `RoadBuilder` nutzt dieselben Flächen über `NeonPalette.flat()` (im linearen Raum multiziert), aber Rand- und Haltlinien mit 0,75 statt 0,55 und die gelben Linien mit 0,8 statt 0,7: das Mockup schneidet die Flächen zu weiß ab, Godots ACES drückt sie unter 1,0. Die Streifen der Überwege bleiben auf 0,55 wie im Mockup – als eigene Fläche, sonst leuchtet die Kreuzung über den Zielwert.
- Haltelinie nur auf der ankommenden Spur: 3.7 × 0.35
- Zebrastreifen: Streifen 0.5 × 2.4, Schritt 1.0, von −3.5 bis 3.6 quer zur Fahrbahn
- Gehwegfliesen ca. 1.5 m, 1-px-Fugen

## Gebäude

- Grundfläche nah 5–9 m, fern 7–13 m, Lücke 0.8–1.6 m; Detailbereich bis 46 m, Skyline bis 84 m (dort nur 75 % belegt)
- Höhe nah 6–18 m (+30 %: +10–30 m, + bis 8 m zur Mitte hin), fern 10–45 m
- Staffelgeschoss bei h > 14 mit 55 %: Grundfläche × 0.55–0.8, Höhe 4 … 0.6·h
- Fenster: Textur 2 px pro Meter, Fenster auf jedem zweiten Pixel, Leuchtdichte 0.18–0.5, 8 % komplett hell, Farben `WINDOW_WARM/COOL/MAGENTA`, Helligkeit 0.35–1, Emission 1.25
- Godots Nebel dimmt das Fensterleuchten schwächer als der Nebel des Mockups. Der Fassaden-Shader dimmt die Emission zwischen 70 m und 260 m auf 0,35 – wie der Mockup-Nebel.
- Dachaufbauten (nah): bis 3 Kästen 0.8–1.6 × 0.5–1 × 0.8–1.6 (je 60 %), 30 % Wassertank r 0.8, h 1.4
- Antenne bei h > 22 mit 70 %: Mast 0.12 × 4; rotes Blinklicht 0.3³, Zyklus 1.6 s, 0.25 s an
- Neon-Dachkante 40 %, Energie 2.2, Stärke 0.12
  - Abweichung: Godots Tonemap drückt die Werte unter 1,0, darum `NEON_ENERGY` 3,6.
- Fassadenfarben `BUILDING_BASE`, Dach sehr dunkel

## Laternen

- Alle 9 m ab 13 m vom Kreuzungsmittelpunkt bis 76 m, beidseitig bei ±4.35
- Mast 5 m, Leuchte auf 4.9; Farbe abwechselnd `LAMP_WARM`/`LAMP_COOL`
- Echtes Licht: Reichweite 13, nur die nächsten (Mockup: max. 12); sonst nur Emission und ein additiver Bodenkegel r = 3, Deckkraft 0.42
- Godots Licht-Einheiten sind anders als Three.js: `LightBudget.LIGHT_ENERGY` steht auf 14 wie die Mockup-Stärke und ergibt denselben Eindruck auf dem Asphalt. Der Bodenkegel nutzt die Fallkurve des Mockup-Verlaufs: 1 in der Mitte, 0,35 auf halbem Radius.
- Abweichung: Der Leuchtkopf leuchtet mit 4,6 statt der Mockup-Stärke 3,2 und der Bodenkegel mit Deckkraft 0,5 statt 0,42. Das Mockup schneidet beide zu weiß ab; Godots ACES drückt dieselben Werte, ohne hellere Kerle bleibt der Glow-Anteil weit unter dem Mockup.

## Neonschilder

- Senkrecht (65 % je Fassade, nur h > 8): RAMEN, HOTEL, BAR, SUSHI, TAXI, CLUB, NEON, PIXEL, DISCO, KEBAB, BYTE, NUDEL; Höhe = Buchstaben × 0.9 + 0.3, 0.18 dick, 1.15 tief, 0.7 vor der Fassade, Höhe 5 … 12
- Waagerecht über Läden: 24/7, ARCADE, KARAOKE, CAFE, VOXEL BAR, NOODLES, KIOSK, TATTOO, PIZZA, LIVE; auf 3.3 m, Breite min(0.7·Fassade, Buchstaben × 0.55 + 0.6), 0.85 hoch; Leuchtband auf 2.6 m
- Dach-Billboards (h > 18, 20 %): PIXEL, VOXEL, NEON, BYTE; 2.6 hoch
- Schrift 8 px Press Start 2P, Fläche Weiß × 2.6, Rand Neonfarbe × 1.6
- Flackern (25 % der Schilder): in den letzten 0.4 s eines 5.3-s-Zyklus schnelles An/Aus, aus = 0.25

## Ampeln

- Fahrzeugampel je Zufahrt: Mast 5.6 hoch bei rechts·(R + 0.45) und −(STOP + 1) vor der Kreuzung; Ausleger 2.6 lang auf 5.5 m; Kopf 0.5 × 1.35 × 0.5, Lampen 0.3³ (rot 5.4, gelb 4.95, grün 4.5)
- Phasen: NS_GREEN 12 → NS_YELLOW 2.5 → ALL_RED 2 → EW_GREEN 12 → EW_YELLOW 2.5 → ALL_RED 2 (Zyklus 31.5 s)
- Fußgänger queren die NS-Straße, wenn EW Grün hat (und umgekehrt); Grün 12 s, in den letzten 4 s blinkt es mit 3 Hz
- Fußgängerampel: Mast 2.3, Kopf 0.36 × 0.7 × 0.36, Lampen 0.26 (rot 2.68, grün 2.32), bei (±4.45, ±7.1) bzw. (±7.1, ±4.45)
- Lampe an: Farbe × 3.2, aus: Farbe × 0.07

## Sichtbarkeit und Performance (Phase 10.D)

- Abweichung vom Mockup: `VisibilityFade` blendet Meshes fern der Kamera aus – Figuren und Hunde von 120 m bis 180 m, Autos von 240 m bis 320 m (`CITIZEN_END 180`, `CITIZEN_FADE 60`, `CAR_END 320`, `CAR_FADE 80`). Das Mockup blendet Figuren nicht aus, zeichnet aber nur bis far 400; die Ausblendung senkt die Draw Calls der weiten Übersicht von 1562 auf 384.
- Begründung: Figuren sind die größten Draw-Call-Fresser (1079 von 1562 in der Übersicht). Die Ausblendung betrifft nur Entfernungen über 120 m, dort sind die Figuren nur wenige Pixel groß. Ein Bildvergleich mit und ohne Ausblendung (Overview, fov 48) zeigt 45 von 921.600 geänderten Pixeln, mittleres Helligkeitsdelta 0,004 – das Aussehen der 10.B-Bilder bleibt unverändert.
- Messwerte ohne VSync (160 Bürger:innen, 60 Autos): Standardpose 16,67 ms/Frame (60,0 fps), 756 Draw Calls; Übersicht (Distanz 380) 16,67 ms/Frame, 384 Draw Calls; Straßenansicht (Distanz 30) 553 Draw Calls. Vorher: 942 / 1562 Draw Calls bei derselben Framezeit.

### Lampen umschalten bei Phasenwechsel (10.D)

- Vorher setzte jeder Phasenwechsel alle Ampellampen neu (`refresh_all`), und blinkende Fußgängerlampen wurden alle 0,05 s komplett neu geschrieben. Das schrieb rund 500 MultiMesh-Werte je Wechsel; über die Messzeit wechselten 420 Phasen. Profil: nur das Stilllegen des Ampel-Schaltens (`off:traffic`) erreichte die 16,67-ms-Grenze; Bürger:innen, Autos, Zonen, Laternen, Schatten und Nachverarbeitung kosteten je einzeln nicht genug.
- Nachher: [method TrafficLayout.lamp_groups] liefert die Lampen-Indizes je Kreuzung, ein Wechsel setzt nur deren Lampen, und unveränderte Energien werden nicht geschrieben. Der Spiegel `_levels` bleibt über `lamp_level` testbar.
- Vorher/Nachher im Fenster (160 Bürger:innen, 60 Autos, ohne VSync gemessen): 25,5–26,1 ms/Frame (38–39 fps) → 16,67 ms/Frame (60,0 fps); Draw Calls im Viewport 576–578 → 573; Schattenpass 533–539 → 510; Draw Calls insgesamt (Viewport + Schatten) 1111–1120 → 1085. Mit VSync bedeuten die 16,67 ms die Bildrate, nicht die echte Kostenzeit; ohne VSync bleibt dieselbe Framezeit stehen.

### Zielkorridor nach den Paketen 11.9–11.11 (Abweichung)

- Die Referenzbilder beschreiben die kleine Rasterstadt von Phase 10; die Pakete 11.9–11.11 („Große Karte“ mit Radius 236, Zonenringe, Vorstadtrand, Horizont) haben die Welt absichtlich verändert. Der Korridor aus Phase 10.B (Helligkeit ±25 %, Glow ±40 %) ist gegen die große Stadt nicht mehr erfüllbar: `lum_report.py` meldet im Endzustand Übersicht +8,3 % (im Korridor), Straße +30,1 %, Kreuzung +35,7 %, Skyline −10,5 %; Glow −48,8 %, +167,3 %, +93,1 %, −91,5 %. Die Werte schwanken von Lauf zu Lauf, weil Ampeln und Bürger:innen vom Simulationsstand abhängen. Nachjustieren der Look-Knebel würde die Absicht der Zonenpakete zerstören; die Abweichung bleibt stehen.

## Fußgänger:innen (Teilauszug)

- 34 Personen, 1.1–1.7 m/s, Größe × 0.78–1.15, Statur × 0.88–1.22
- Haut `SKIN_TONES`; Kleidung #2b2d42, #8d1e5a, #1e6f8d, #3a3a3a, #6b2fa0, #1f7a4a, #a0522d, #d0d0d8, #1a1a2a, #b03a2e; Haar natürlich, 20 % neon
