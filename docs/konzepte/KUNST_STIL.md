# Kunst-Stil: „Neon Pixel Noir“

Das frühere Browser-Mockup (`mockup/index.html`) ist nur noch in der Git-Historie.

## Grundregeln

1. **Alles ist aus Würfeln.** 1 Voxel = 0,1 m bei Figuren und Requisiten, 0,5 m bei Gebäuden. Keine Rundungen, keine weichen Normalen.
2. **Immer Nacht.** Dunkle, entsättigte Grundflächen (Violett-, Blau- und Anthrazittöne), dazu wenige, sehr helle Neonakzente. Licht kommt von Fenstern, Laternen, Schildern und Scheinwerfern.
3. **Pixelraster.** Die Welt wird in niedriger Auflösung gerendert (Standard 360 px Höhe, in den Einstellungen 180–720), hart hochskaliert. Die UI bleibt scharf. Texturen klein (Fenster: 2 px pro Meter), Filter `nearest`.
4. **Glow nur auf Leuchtendem.** Grundflächen leuchten nie. Was leuchtet, leuchtet stark (HDR-Energie 2–5) und hat einen klaren Farbton aus `NeonPalette`.
5. **Nebel** in Violett verschluckt die Ferne. Die Skyline verschwimmt in Lila.

## Farbpalette

Quelle der Wahrheit: `src/core/neon_palette.gd`.

| Rolle | Farbe |
|---|---|
| Himmel | `#07040f` |
| Nebel | `#120826` |
| Asphalt / Gehweg / Bordstein | `#15131d` / `#2a2536` / `#3a3448` |
| Neon | Pink `#ff2fd0`, Cyan `#22e7ff`, Gelb `#ffe14a`, Grün `#7cff4f`, Orange `#ff6a2a`, Violett `#a05cff` |
| Laternen | warm `#ffc070`, kühl `#9fe6ff` |
| Ampel | Rot `#ff2a3a`, Gelb `#ffb020`, Grün `#2aff8a` |

## Stadt-Elemente (Checkliste)

- Straßen: 2 Spuren je Richtung möglich, doppelte gelbe Mittellinie, weiße Randlinien, Haltelinien, Zebrastreifen an jeder Kreuzung
- Gehwege: erhöht (Bordstein 0,18 m), Fliesenraster, Laternen alle ~9 m
- Kreuzungen: Ampelmasten mit Auslegern über der Spur, Fußgängersignale an beiden Enden jedes Überwegs
- Hochhäuser: Staffelgeschosse, Dachaufbauten (Klima, Wassertank, Antenne mit blinkendem Rotlicht), Neon-Dachkanten
- Neonschilder: senkrecht abstehend (RAMEN, HOTEL, BAR …), waagerecht über Ladenfronten, Dach-Billboards; manche flackern
- Leben: Bürger:innen in Bewegung, manche mit Hund an leuchtender Leine, Grüppchen vor Läden

## Figuren: Vielfalt per Datenmodell

`CitizenProfile` (Resource) kombiniert Merkmale **unabhängig voneinander**:

| Merkmal | Werte |
|---|---|
| `height_scale` | 0,78 – 1,15 (klein bis groß) |
| `build` | schmal / mittel / breit (Torsobreite 0,9 – 1,2) |
| `presentation` | `FEMININE`, `MASCULINE`, `ANDROGYNOUS` (beeinflusst nur Wahrscheinlichkeiten für Frisur und Kleidung, nie das Verhalten) |
| `skin_tone` | 6 Töne aus `NeonPalette.SKIN_TONES` |
| `hair_style` | kurz, lang, Dutt, Irokese, Glatze, Cap |
| `hair_color` | natürlich oder neon |
| `outfit` | Hose / Rock / Kleid; Oberteilfarbe; optional Jacke |
| `accessory` | keins, leuchtendes Handy, Kopfhörer, Regenschirm |
| `walk_speed` | 1,1 – 1,7 m/s |
| `has_dog` | ca. 25 % → `DogProfile` (Größe 0,6 – 1,1, Fellfarbe, Ohren hoch/hängend) |

Keine Klischees: Jede Kombination ist erlaubt, Kleidung ist nie an `presentation` gekoppelt, sie wird nur wahrscheinlicher.
