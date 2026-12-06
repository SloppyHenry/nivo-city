# Street network template: Neontal center

**Image:** [`../reference/strassennetz_vorlage.svg`](../reference/strassennetz_vorlage.svg)
(1 unit = 1 m, north up).
**Generated with:** `python3 -I tools/dev/karten/strassennetz_vorlage.py .` The coordinates in the
script are the source; change them there and regenerate the image.

The city is not one big grid: each district has its own street pattern. The order of work is
street network first, then blocks (the areas between streets become lots), then districts and
buildings.

## Street classes

| Class | Roadway | Sidewalk | Markings | Traffic lights | Example |
|---|---|---|---|---|---|
| Main axis | 2 × 2 lanes (16 m) | 8 m | solid, median island at plazas | yes | Broadway |
| Boulevard | 2 × 2 lanes + 6 m central promenade | 5 m | solid | yes | Kulturmeile, Zentralallee |
| Collector | 2 lanes (9 m) | 3 m | dashed | at main axes | Uferstraße, Gartenallee, Laternengasse |
| Grid street | 2 lanes (8 m) | 3 m | standard | standard | Türmeviertel |
| Residential street | 6 m, one surface | none or 1.5 m | none | no, right before left | suburban loops |
| Alley | 4–5 m | shared surface | none | no | Altstadt |
| Park path | 3 m, pedestrians only | – | glowing line on both edges (cyan) | – | Stadtpark |
| Gravel path | 3.5 m, no curb | – | glowing stones every 2 m on both edges (violet) | – | park edge, fields |
| Highway | 2 × 2 lanes of 3.75 m + 2 m median + 3.5 m shoulder each (24 m) | – | dashed lane lines, edge lines, green median | never | A1 Kronbahn |
| Ramp | 8 m, two lanes | – | dashed | no | A1 interchanges |
| Forest path | 2 m, max. 25 % slope | – | glowing mushrooms every 5 m next to the path, alternating sides (mint) | – | woods in the park |

Turning circle: radius 11 m. Curves of residential streets have a radius of at least 20 m.

## Network per district

| District | Area (x, z in m) | Pattern |
|---|---|---|
| Canal + Uferstraße | z −452 … −428 | Canal; Uferstraße (collector) at z = −428 across the whole width |
| Kulturmeile | x −452 … 220, z −428 … −308 | Boulevard at z = −352; cross streets only every 88 m; long blocks for opera, museums etc. |
| Türmeviertel | x −220 … 220, z −308 … 176 | 44 m grid. One superblock 44 … 132 / 44 … 132 (street pieces x = 88 and z = 88 removed) |
| Zentralallee | x = 0, z −428 … 282 | Boulevard from the canal over Rathausplatz and Neonplatz to Bahnhofsplatz |
| Altstadt | x −452 … −220, z −308 … 176 | Grown: star-shaped market square at (−300, −60). Laternengasse as a winding N–S collector, Hafengasse to the west, alleys in between. No grid. |
| Werkviertel | x 220 … 452, z −428 … 176 | Large 88 m blocks (streets only on every other grid line); Passstraße arrives from the NE at (352, −352) |
| Bahnhofsviertel | x −176 … 132, z 176 … 452 | Fan: two collectors from Bahnhofsplatz (0, 282) diagonally to the NW and NE; main station 120 × 52 m; tracks to the south |
| Stadtpark | x −452 … −176, z 176 … 452 | No cars; paths around a lake; the Broadway ends at the park gate |
| Vorstadt | x 132 … 452, z 176 … 452 | One straight collector (Gartenallee, x = 308) with loops (Bogenweg, Ahornschleife, Birkenring) and turning circles; houses face the street, many trees |

## Broadway

- Straight line **x = −z/2 + 11**, from the canal (237, −440) to the park gate (−165, 352), about
  890 m long. A bridge over the canal connects it to the northern bridge.
- The constant 11 makes sure the Broadway never hits an existing grid junction, so there are only
  four-way junctions, no six-way ones.
- At four places the sharp wedges become **plazas**: Opernplatz (× Kulturmeile), Lichterplatz
  (× x = 88), Neonplatz (× Zentralallee), park gate.
- At every crossing a grid street either crosses with traffic lights or ends at the plaza
  (pedestrian area). At the four plazas the grid streets end, elsewhere they cross.
- Blocks cut by the Broadway: the leftover triangles become plazas, kiosks or green space. Buildings
  only stand on the rectangular parts (stepped edge towards the Broadway).

## Connections to the outside

| Connection | Place at the edge |
|---|---|
| Northern bridge | Broadway bridge (237, −452) |
| Passstraße | Werkviertel NE, (452, −400) |
| Velahafen | Hafengasse (−452, −20) |
| Industry east | z = 0, eastern edge |
| Südstraße | x = −88, southern edge |
| Gartenstadt | Gartenallee x = 308, southern edge |
