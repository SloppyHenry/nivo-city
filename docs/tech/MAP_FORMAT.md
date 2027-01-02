# Map format v3 (v1 and v2 stay readable)

A map is a folder with `karte.json` and optional image files. The game only reads text and images:
**never code, resources or scripts**. Only `JSON.parse_string` is used, never `load()` or
`ResourceLoader` for map content; model names stay plain strings.

Structure: `MapData` (`src/world/maps/map_data.gd`), translation into the street plan via
`MapPlan`, validation by `MapValidator`, file access through `MapStore`. `MapSource`
(`src/world/maps/map_source.gd`) decides whether the default plan uses the Neontal map or the
legacy path (`street_plan.json` plus overrides); with `MapSource.enabled = false` the legacy path is
always used.

## Folders

| Location | Purpose |
|---|---|
| `user://karten/<name>/` | Player maps. `<name>`: `[a-zA-Z0-9_-]`, 1–40 characters; `../` is rejected (`MapStore.user_dir`). The file lives directly in the folder: `user://karten/<name>/karte.json`. |
| `res://resources/karten/neontal/` | Bundled map of the city Nivo (stored name "Neontal", shown as "Nivo"; the game's default). |

Next to `karte.json` there may be `hoehe.png` (height field), `viertel.png` (painted districts) and
`vorschau.png` (preview image). They are reserved but not read yet (`MapData.EXTRA_FILES`).
Zones (`zonen`) do not replace `viertel.png` or the list `viertel`; they add to them, so maps
without zones stay byte for byte the same.

## Keys of `karte.json`

| Key | Content |
|---|---|
| `version` | Format version `1`, `2` or `3`, see "Versions and features". |
| `braucht` | **v3 only.** Sorted list of features the map uses (`bauart`, `gewaesser`, `hafenbecken`, `liegeplatz`, `orte`, `profil`, `rand`, `starts`, `startwert`, `trasse`, `ubahn`, `umgebung`, `wasserbau`, `zonen`), see "Versions and features". |
| `name` | Display name of the map. |
| `groesse` | `{breite, tiefe}` in meters (extent of the map). |
| `grenzen` | `[x0, z0, x1, z1]`, built-up area in the xz plane. |
| `kern_halb` | Half edge length of the core in meters (plan meta `half_extent`). |
| `startwert` | Random seed of the map. |
| `spieler_start` | `{x, z, rot, gesetzt?, modus?, name?}`; `gesetzt = true` is the player start set with the "Start" tool, otherwise a placeholder `(0, 0, 0)`. This is the main start; `modus`/`name` see `starts`. |
| `starts` | **Optional** (feature `starts`). Further player starts `{x, z, rot, modus?, name?}`: `rot` view direction in degrees (yaw), `modus` `auto` (default, left out) or `fuss`, `name` at most 200 characters. At most 64 starts in all. A multiplayer server spreads joining players over main start and `starts` in turn. |
| `zonen` | **Optional** (feature `zonen`). Zones `{art, name, stil, geschosse, dichte, punkte}`: `art` one of `wohnen`, `gewerbe`, `industrie`, `park`, `altstadt`, `hafen`, `frei`; `name` district name; `stil` catalog district (e.g. `ALTSTADT`, empty = default of the kind); `geschosse` `[min, max]` storeys 0–60; `dichte` 0–1; `punkte` polygon `[[x, z], …]` with 3–2,000 points. At most 2,000 zones; the last one lies on top. |
| `orte` | **Optional** (feature `orte`). Special places: points `{art, name, x, z}` of `art` `mission`, `laden`, `tankstelle`, `aussicht`, the boat berth `liegeplatz` (feature `liegeplatz`; also `richtung`, the bow's direction in degrees as yaw; a berth without enough water stays empty), and areas `{art, name, punkte, richtung?}` of `art` `parkplatz` (with `richtung`, parking direction in degrees) and `sperrzone` (no-go area: nothing is placed automatically, no AI drives or walks). At most 5,000 places. The first `laden` named `Pommesbude` is where the fries stand stands (moved to the nearest place clear of houses, streets and water); a map without it has no stand. |
| `max_steigung` | List of at most 12 slope limits per class (empty = default). |
| `knoten` | List `{id, x, z, y}`; segment end points, `id` unique. |
| `segmente` | List `{id, a, b, class, kind, name, points, profil?, profil_hand?, bauart?, trasse?}`; `a`/`b` = existing node IDs, `points` = at most 5,000 inner points `[x, z, y]` (polyline; end points are in `knoten`). `kind`: `strasse` (street), `parkweg` (foot, gravel or forest path), `gleis` (rail), `bruecke` (bridge over the canal band). `profil`/`profil_hand`: stored street heights, see "Street heights" below. `bauart`: built as bridge or tunnel, see "Bridges and tunnels" below. `trasse`: horizontal alignment, see "Alignment" below. |
| `gebiete` | List `{name, rect, polygon}`; `rect` = `[x0, z0, x1, z1]`, `polygon` = `[[x, z], …]`. |
| `kanal` | `[x0, z0, x1, z1]` of the canal band, or an empty list. |
| `plaetze` | List `{name, x, z, kind, radius, rx, ry, angle_deg}`; `kind`: `bw` (Broadway ellipse) or `rund` (round). |
| `tore` | List `{name, x, z}` of connections to the outside. |
| `wendehammer` | List `{x, z, radius}` of turning circles. |
| `gebaeude` | `{gesetzt, entfernt, startwert}`: placed houses `{key, x, z, rot}`, removed generated houses `{x, z}`, seed of the building planner. |
| `gruen` | `{flaechen, objekte}`: green areas `{points: [[x, z], …]}` (at least 2 points) and single plants `{key, x, z}` (same structure as `GreeneryData`), optionally with `rot` (degrees), `scale` and `y` (height above the ground in m, for signs on house walls). A key suffix `_s0`…`_s3` is the snow stage of a plant, so size variants are named by word instead (growth brush: `gras/fels_klein_s0` … `gras/fels_riese_s0`, `gras/schilf_klein_s0` … `gras/schilf_hoch_s0`). |
| `props` | List `{typ, x, z, rot, text?}` of small objects; `text` only for signs. `typ` `partyschiff` moors the party ship: (x, z) is the edge of the bank, the pier runs out along −Z of `rot` and needs about 25 m of water. `flussportal` ends a city river of up to 88 m in a vaulted wall: (x, z) is the middle of the wall, the river comes from +Z of `rot`. |
| `haltepunkte` | Optional list `{art, x, z, rot}` of stops set with the "Halte" tool: `art` is `taxi` or `bus`, (x, z) lies on the roadway line, `rot` (degrees, yaw) is the driving direction whose right-hand kerb gets the stop. Marked taxi stands replace the automatic ones; marked bus stops replace the randomly placed shelters. |
| `viertel` | List of painted districts `{name, x, z}`: a block whose polygon holds the point gets that catalog district. Optional since zones. |
| `gelaende` | **v2 only, optional.** Height grid (see below). Without it the map is flat. |
| `umgebung` | **Optional (feature `umgebung`).** Time of day and weather the map starts with, see "Time of day and weather" below. |
| `rand` | **Optional (feature `rand`).** How the world ends at the map border, see "Map border" below. |
| `ubahn` | **Optional (feature `ubahn`).** Subway: lines, stations, tracks, see "Subway" below. |

All coordinates are meters, `y` is the height. `class` is a class name from
`StreetPlanData.CLASS_NAMES` (`MAIN`, `BOULEVARD`, `GRID`, …), empty for `gleis`. Segments are
polylines; one-way streets do not exist yet.

## Zones, places and starts (game API)

- `MapZones.district_at(map, p)` / `MapZones.districts(map)`: district name at a point and all
  named zones with their centres (labels of a game map). `MapZones.zone_at`, `fill_rules`.
- `MapPlaces.of_kind(map, art)`: every place of a kind; `MapPlaces.blocked_at(map, p)`: whether a
  point lies in a no-go area (`blocked_areas` for many queries).
- `MapStarts.all(map)`: every start, main start first, as `{x, z, rot, modus, name, haupt}`.
- The editor's district filler takes the zone at a block's centre: its style (or the kind's
  default), only models whose height fits the storeys (3 m per storey), thinned to the density;
  a park zone stays empty. No house and no brushed plant lands in a no-go area.
- The map check reports a start in a no-go area (error), a zone without a drivable street within
  25 m (hint) and overlapping zones (hint).

## Validation (`MapValidator`, `MapStore`)

- File at most **16 MiB** (`MapData.MAX_BYTES`); larger files are rejected.
- All numbers finite and within the **world limit of ±20,000 m**; `id`/`a`/`b` are integers, every
  segment refers to existing nodes (duplicate IDs are not allowed). All keys above must be present;
  `grenzen` and `kanal` are either empty or have exactly 4 numbers.
- List limits: at most 100,000 nodes and segments, 5,000 points per polyline or polygon, 300,000
  entries per list, 200 characters per text, at most 12 values in `max_steigung`.
- `kind` only `strasse`/`parkweg`/`gleis`/`bruecke`, plaza kind only `bw`/`rund`; building and
  plant model names only `[a-z0-9_]+(/[a-z0-9_]+)+` (at least one slash, e.g.
  `hochhaeuser/artdeco`). No `..`, no paths, no code.
- **Version check:** a missing `version`, a non-number, `< 1` or greater than `MapData.VERSION` is
  rejected, and so is any entry of `braucht` this game doesn't know (`MapFeatures.problem`, German
  message, see "Versions and features").
- Errors are collected (at most 20 lines) and reported in `MapStore.last_errors`; the map is then
  not loaded. `MapStore.save_map` validates with the same checker before writing and creates the
  folder if needed.

## Regenerating Neontal

The bundled Neontal map is version 2 (with terrain). It is derived from the frozen version 1 base
`tools/dev/data/neontal_v1/karte.json`:

```bash
godot --headless --path . -s tools/dev/abnahme/b7_neontal_v2.gd
```

Optional `-- out:<folder>` (default `res://resources/karten/neontal`). The result is byte-identical
on every run (fixed seeds). Steps: connect the northern bridge to the Broadway, outer districts with
organic edges, trim street and rail ends to about 50 m beyond the districts, close loose pieces
under 100 m and gaps under 4 m, turning circles at real dead ends, add terrain (`b7_terrain.gd`:
flat core, hills up to about 20 m, streets and rails stay within the limits of `StreetGrades`).
`tools/dev/abnahme/b7_check_map.gd` prints the "ready to play?" findings of a map.

The old converter `tools/dev/karten/map_convert_neontal.gd` remains for the legacy path
(`test_map_neontal.gd` compares the base with the old plan). Changing the map changes its SHA-256
and therefore the key of the planning cache (`PlanCache.key_for`); the old cache is discarded
(`test_neontal_v2.gd`).

## Terrain (v2, `gelaende`)

A pixel height grid (`HeightField`, `TerrainCodec` in `src/world/terrain/`) made of cells of
`zelle` meters (default 8). The key is absent as long as nothing has been painted or generated; the
file then stays **version 1** and byte-identical.

| Key | Content |
|---|---|
| `ursprung` | `[x, z]` of the top left corner of the grid in meters. |
| `zelle` | Cell edge in m (2 … 64). |
| `breite`, `tiefe` | Cells in x and z (each ≥ 2, at most 1,000,000 in total). |
| `hoehe` | base64 of deflate(float32 bytes, `breite·tiefe` values, meters above street level, row by row). |
| `wasser` | base64 of deflate(bytes, 0 = land, 1 = water). |
| `boden` | base64 of deflate(bytes, 0 meadow, 1 field, 2 forest, 3 wasteland). |
| `gewaesser` | **Optional.** Rivers and lakes as objects (see below). Absent if there are none, so older maps stay byte-identical. |

### Water bodies (`gelaende.gewaesser`)

A list of at most 256 objects (`WaterSet`, `WaterCodec` in `src/world/terrain/water/`):

| Kind | Content |
|---|---|
| `{"art": "fluss", "punkte": [[x, z, breite, tiefe, spiegel], …]}` | River line, source first, 2 … 5,000 points (the editor writes one every 6 m). `breite` 0 < b ≤ 200 m, `tiefe` 0 … 20 m below the water level, `spiegel` = water level in m. The level never rises along the flow; when loading it is forced monotone (running minimum, never below the sea level −0.4 m). |
| `{"art": "see", "punkt": [x, z], "pegel": y}` | Lake: the depression of the height grid around `punkt` that lies below `pegel` (4-neighbour fill, at most 40,000 cells). The cells are not stored, they are derived from `hoehe` on load. |

The river bed is not written into `hoehe`: it is a height layer computed from the line (smooth U
below the level, banks rising to the natural ground, 2 m mesh on river tiles), so removing a river
leaves the terrain untouched. Sea and canal keep the global level and the `wasser` cells.
`HeightField.is_water_at` covers `wasser` cells, rivers (within half the width) and lakes;
`HeightField.water_height_at` returns the river or lake level, −0.4 m over sea cells and NAN on
dry land. Unknown kinds or broken values reject the whole map (`MapValidator`).

**Dry land** (`WaterDry`, Rust `WaterNative.wet_shapes` / `spawn_point`): on a map with
`gewaesser`, generated houses and all planned plants and furniture whose footprint reaches into a
river or lake (1 m margin) are left out, in the game and on the game server alike (both plan
through `CityPlan`); pedestrian destinations follow, as they come from these places. Maps without
`gewaesser` plan exactly as before. Hand-placed houses stay where the player put them. Players
spawn at the street point nearest to the player start that lies at ground level: not more than
6 m below the ground (tunnel), not more than 3 m above it (bridge), not within 3 m of a river,
lake or sea cell; streets built as tunnel or bridge never count.

### Water structures (`gelaende.wasserbau`)

Optional, feature `wasserbau` (`WaterWorks`, `WorksCodec` in `src/world/terrain/water/`):
`{"stufe": m, "bauwerke": [ … ]}`, at most 256 structures with 2 … 500 points. `stufe` is the drop
from which a river step is drawn as a waterfall (smaller drops as rapids; default 3 m). Every
structure has `art`, `punkte` (`[[x, z], …]`), `krone` (top height), `pegel` (water level next to
it) and `tiefe` (depth below the level):

| `art` | Extra keys | Effect |
|---|---|---|
| `mauer` | `seite` (±1, land side left/right of the drawing direction) | Vertical shore wall: land behind it flat at `krone` for 10 m (then back to the hillside), water side dredged to `pegel − tiefe`. |
| `kai` | `seite` | As `mauer`, with bollards every 12 m and a glowing edge. |
| `becken` | `offen` (indices of edges without wall, the mouth) | Harbour basin: polygon dug to `pegel − tiefe`, quays on the closed edges; `pegel` is the water it opens to. |
| `staumauer` | `strasse` (bool) | Dam from the first to the second point; body raised to `krone`, walkable crest (optional road), overflow as waterfall on the air side. Its lake (cells below `pegel` behind the dam, the dam counting as a wall) is filled again from `hoehe` on load. |

`leitern` (optional, at most 512) holds ladders on quay walls as `[x, z, degrees, krone, pegel]`:
the point on the edge of the water, the direction towards the water (0 = +z), the top of the wall
and the water level. Players climb them with the use key, passers-by in the water head for them.

Like river beds, structures are height layers of the fine terrain mesh, not written into `hoehe`.
`HeightField.is_water_at`/`water_height_at` include basins and dam lakes. Waterfalls set by hand
are stored in the river levels themselves (the level drops at once; it still never rises).

### Harbour basins (`gelaende.hafenbecken`)

Optional, feature `hafenbecken` (`HarbourBasins` in `src/world/terrain/water/`): a list of at most
64 basins `{"punkte": [[x, z], …], "tiefe": m}` in the flat city water of the world map (level
−0.20 m). Each has an even depth (up to 20 m) and upright edges; where it overlaps a city river it
dredges the river bed, elsewhere the river stays as it is. Where basins overlap, the deeper one
counts. The ground (`hoehe`) must be 0 m there and a few metres around: under higher ground city
water is land. Unlike `wasserbau` basins they join the city rivers at one level.

**Version rule:** the writer stores `version: 2` if `gelaende` is present and nothing from
"Versions and features" is used, otherwise 1 (or 3 with features). `MapValidator` checks dimensions, cell size, cell count and
base64 characters and unpacks the three fields once; if that fails, the map is rejected.

**In the game:** sea water lies at −0.4 m (cells below that or with `wasser` = 1 are water);
rivers and lakes lie at their own level (see "Water bodies"). Streets and
rails get a longitudinal profile (see "Street heights"). Houses stand on the lowest point of their
footprint. Embankments and cuts come from `ConformedHeight` in the terrain mesh.

## Street heights (`profil`, optional)

A segment may carry its longitudinal profile:

| Key | Content |
|---|---|
| `profil` | List `[s, y]` (at most 5,000 entries): `s` = distance in m from node `a` along the polyline (first entry 0, increasing, last entry = polyline length ± 0.5 m), `y` = absolute street height in m. Heights between entries are linear. |
| `profil_hand` | `true` if the heights were set by the player (raised or lowered while building). |

The node `y` is the height of the junction: every segment ending there starts at exactly this
height. The `y` of the inner `points` is written to match the profile but only `profil` counts.

**Loading:** a segment with a valid `profil` keeps these heights (also above or below the terrain:
embankment, bridge or tunnel); its nodes are fixed. Segments without one (all maps before this
key, new streets on the terrain) are computed on load (`TerrainFollow`, Rust `StreetProfileNative`):
terrain sampled every 4 m, never below 0 and at least 5 m above a water surface (sea, canal,
lake, river: the street becomes a bridge with ramps), grade limited to the class limit (`max_steigung` or
`StreetGrades`; rails 3.5 %), crests and sags rounded, one height per node chosen so that all edges
keep their limit, a flat plateau on every arm of a junction with three or more arms. Where the limit
can't follow the hillside, the street runs on an embankment or in a cut instead of getting steeper.
A profile whose length doesn't match the polyline (geometry changed) is ignored.

**Saving:** the build mode writes `profil` for every street and rail once the map has terrain or a
raised street. Generating terrain drops all profiles without `profil_hand` (they are recomputed for
the new terrain). The terrain brush doesn't change cells under streets, so stored profiles stay
valid. Splitting a segment splits its profile.

## Alignment (`trasse`, optional)

A segment may carry its horizontal alignment as a chain of elements that join tangentially:
straights, circular arcs and transition curves (clothoids). The geometry is computed in Rust
(`AlignmentNative`, `native/rust/src/alignment`); the same elements serve rails.

| Key | Content |
|---|---|
| `trasse` | `{h, el}`: `h` = heading in radians at node `a` (0 = +x, counterclockwise toward +z), `el` = list (at most 5,000) of `[turn, len, k0, k1]`. `turn` is a heading jump at the start of the element in radians (0 on a smooth alignment, a drawn corner otherwise), `len` the length in m (≥ 0), `k0`/`k1` the curvature in 1/m at start and end (positive = left turn), linear in between: straight `k0 = k1 = 0`, arc `k0 = k1 ≠ 0`, transition curve `k0 ≠ k1`. |

**Loading:** a segment with a valid `trasse` whose end lies within 0.5 m of node `b` is built from
it: sampled every 2 m plus every element joint, ending exactly at `b`; heights come from `profil`
if present, otherwise linear between the nodes and then from the terrain like any street. A
`trasse` that doesn't reach `b` is ignored. Segments without the key (all older maps, freehand
streets) keep their polyline as drawn, so loading an older map changes nothing.

**Saving:** whoever writes `trasse` also writes `points` as its samples, so the polyline matches
the alignment. Splitting a segment or moving its points by hand drops the key (the parts keep
their polyline). A map using `trasse` lists the feature `trasse` in `braucht` (format 3), so an
older game refuses it instead of building different streets.

**Fitting** (`Alignment.fit`, for tools that continue an existing street): the polyline is
reduced to its turning points (Douglas-Peucker with half the tolerance), every turning point gets
the largest arc tangent to both legs whose distance from the turning point stays within the
tolerance, corners too sharp for an arc of 1 m stay corners, neighboring arcs with less than
2 % curvature difference merge.

## Bridges and tunnels (`bauart`, optional)

Every stretch of a street has a construction kind that follows from its height against the natural
terrain and the water (`StreetKind`, Rust `StreetKindNative`): more than 3 m above the ground or over
water a **bridge** (deck, railing, piers; the terrain below stays natural, no embankment), more than
6 m below the ground a **tunnel** (tube with light band; the terrain above stays closed, a cut ends
at the tunnel mouth with a portal and retaining walls), otherwise on the ground or on an embankment /
in a cut. Bridges and tunnels shorter than 8 m stay embankments or cuts. The kinds are not stored;
they are computed again on every load.

| Key | Content |
|---|---|
| `bauart` | `"bruecke"` or `"tunnel"`: the street was built as bridge or tunnel. It is one wherever it leaves the ground by more than 0.5 m, and it crosses other streets without a junction. Missing key = automatic (all older maps). |
| `portal_stil` | `"beton"` (concrete) or `"naturstein"` (natural stone): look of the tunnel portals of this street. Missing key = automatic: natural stone where at least 12 m of hill lie above the road at the mouth, concrete otherwise. |

**Tunnel portals** are models from `resources/models/tunnel/` (`portal_<width>_<style>[_mittelwand][_winter].glb`,
width = road width in m with `_` for the point, e.g. `4_5`). The model with the road width of the street is
placed at each mouth; the winter variant shows while snow covers the ground. The tube starts at the
`roehre` anchor of the model (extras `anschluesse_json`). Swapping the look means swapping the folder content.

**Too short over water:** a street whose ramps can't reach the 5 m water clearance within the grade
limit is refused while building, with the missing height as reason. Piers are placed from the whole
bridge run, so a partial rebuild puts them at the same spots as a full one.

**Crossings:** two streets crossing on the ground meet in a junction at one height. A crossing with
at least 5 m height difference (or with a street built as bridge or tunnel) has no junction: the
profiles, the street graph, traffic and pedestrians keep both levels apart. Less than 5 m between a
bridge or tunnel and another street is refused while building.

The old canal band (`kanal`, segments of kind `bruecke`) is unchanged: such segments keep their own
deck over the band.


## Time of day and weather (`umgebung`, optional)

`{uhrzeit, tempo, wetter, jahreszeit}` (`MapEnvironment`), set in the editor under
"Karte → Karteneinstellungen …". Map data, not a setting: a new single-player game, a test run
from the editor and a new server world (no saved clock yet) start with it; the admin service's
weather settings (`wetter`, `wetter_manuell`) override it afterwards like before.

| Key | Values | Default |
|---|---|---|
| `uhrzeit` | full night hours 20–23 and 0–5 (the game always looks like night; the HUD counts 6–20 as day) | `21` |
| `tempo` | `0` (clock stands still), `0.5`, `1` (one game hour per real minute), `2` | `1` |
| `wetter` | `wechselnd` (by season) or one situation of `WeatherSettings.SITUATIONS`, kept as a manual situation without end | `wechselnd` |
| `jahreszeit` | `fruehling`, `sommer`, `herbst`, `winter`; snow situations only in winter | `winter` |

The writer stores `umgebung` only if a value differs from the default. The server keeps start
hour and speed as `uhr.tag {start, tempo}` next to `uhr.sekunden` (only when not 21:00/normal, so
older save games stay the same); clients compute the time of day from it (`SaveGame.clock_hours`).

## Map border (`rand`, optional)

`{art, breite}` (`MapEdge`): `art` is `meer` (ground falls below the sea level towards the border,
water to the horizon), `berge` (ground rises, mountain ring in the distance) or `dunst` (plain that
fades into a haze wall); `breite` is the width of the border strip in meters (40–600, default 160).
Choosing a kind runs the terrain step `MapEdgeNative.shape` (Rust) once: it changes only cells
closer than `breite` to the border of the height grid, cells under streets keep their height (a
causeway into the sea, a pass through the mountains); the result is stored in `gelaende` and is one
undo step. Streets that end within 120 m of the border get an exit piece that runs on into the far
scenery. While playing, a soft border keeps player and car on the map: from 90 m before the border a
hint asks to turn back, inside 35 m the movement towards the border is braked to zero at the border;
driving along or away from it is never braked.

## Subway (`ubahn`, optional)

`{linien, bahnhoefe, strecken}` (`MapMetro`, Rust `native/rust/src/metro`). Heights `y` are the rail
top, headings `h` radians in the xz plane (0 = east, clockwise seen from above), `id` whole numbers
from 1, unique per list.

| List | Entry | Limit |
|---|---|---|
| `linien` | `{id, name, farbe, halte, takt, wagen, zug}`: `farbe` six hex digits, `halte` station ids in order, `takt` seconds between trains (30–3600), `wagen` 1–4, `zug` `stadtbahn`, `nachtlinie`, `modern` or `alt` (the same as `stadtbahn`) | 32 |
| `bahnhoefe` | `{id, name, x, z, y, h, art, module, wand, aufgaenge}`: middle and heading of the axis, `art` `flach`, `module` 2–4 of 16 m, `wand` `fliesen`/`beton`/`glas`, `aufgaenge` `[{platz, art}]` with `platz` `a`/`b` (left/right at the start of the axis) or `c`/`d` (at its end) and `art` `treppe` | 200 |
| `strecken` | `{id, a, b, punkte, profil}`: `a`/`b` = `[station, 0 or 1]` (start or end of its axis) or null for an open end | 400 |

`punkte` are `[x, z, h, k, y or null, fest]`, at most 5,000: position, heading, curvature (1/m), a
height set by hand and whether the heading stays. The curve between two points is not stored; three
transition curves follow from position, heading and curvature on both sides (`metro/curve.rs`), so a
track never has a kink. `profil` holds the height supports `[distance, y]`, water already considered.

Trains are not stored or sent: `metro/timetable.rs` computes them from the map and the server clock.
What lies below the ground (stations, tunnels, garages, water beds) is a computed list, too
(`native/rust/src/underground`, class `UndergroundNative`); at least 1 m of earth stays between rooms.

## Versions and features (`version`, `braucht`)

| Version | Since | Content |
|---|---|---|
| 1 | first format | Streets, areas, buildings, greenery, props, stops; flat. |
| 2 | terrain | `gelaende` (height grid, sea/canal cells, soil). |
| 3 | features | Key `braucht` lists the features below that the map uses. |

| Feature (`braucht`) | Keys | Without it an older game would show |
|---|---|---|
| `profil` | segment `profil`, `profil_hand` | streets at recomputed heights |
| `bauart` | segment `bauart` (`bruecke`/`tunnel`) | ground streets instead of bridges and tunnels, crossings as junctions |
| `gewaesser` | `gelaende.gewaesser` | no rivers and lakes, streets through dry beds |
| `trasse` | segment `trasse` | the same line from the sampled `points`, but no exact arcs when edited |
| `zonen` | `zonen` | no zones: no district names, filling ignores them |
| `orte` | `orte` | no mission, shop and parking marks; AI in no-go areas |
| `liegeplatz` | `orte` of `art` `liegeplatz` | nothing: it refused the map because of the unknown `art` |
| `starts` | `starts`, `spieler_start.modus`, `spieler_start.name` | only the main start, always by car |
| `umgebung` | `umgebung` | the usual start at 21:00 with changing winter weather |
| `startwert` | `startwert` or `gebaeude.startwert` beyond ±20000 | nothing: it refused the map with "startwert: keine Zahl im erlaubten Bereich" |
| `rand` | `rand` | no far scenery, no soft border (the shaped border strip stays in `gelaende`) |
| `ubahn` | `ubahn` | no subway |
| `hafenbecken` | `gelaende.hafenbecken` | no harbour basins, land or a shallow river bank in their place |
| `wasserbau` | `gelaende.wasserbau` | no shore walls, quays, harbour basins and dams (no dam lake) |

**Writing** (`MapCodec.to_dict`, `MapFeatures.version_for`): the writer derives `braucht` from the
content (`MapFeatures.used`). With at least one feature the file is version 3 with `braucht`;
otherwise it keeps version 2 (terrain) or 1, byte-identical to before. Version 2 files written by
builds that already stored `profil` or `gewaesser` stay loadable.

**Reading** (`MapFeatures.problem`, called by `MapValidator`): the game loads a map only if
`version ≤ MapData.VERSION` and every entry of `braucht` is in `MapFeatures.KNOWN`. Messages:

- `Die Karte hat Format 4, dieses Spiel kann nur bis 3. Bitte das Spiel aktualisieren.`
- `Die Karte braucht ubahn; das kann dieses Spiel noch nicht. Bitte das Spiel aktualisieren.`

A server adds `spielstand_<n>` to the `braucht` it tells its guests (`MapFeatures.for_guests`,
never written to a map): it stands for the state of the game itself, e.g. room sizes and the
traffic codec. A game too old for the server so refuses to join with the message above. Raise the
number whenever older games no longer fit.

The same check runs on opening a map, on server start (`SERVER Fehler: Karte „…“ nicht ladbar: …`)
and after a download from a server.

**Why a feature list and not only the number:** the generator, the new street route and subway
lines are coming, and each would otherwise need its own version step in a fixed order. With
`braucht` a game can tell exactly which content it lacks and name it, a map that doesn't use a
newer feature stays loadable for older games, and the admin service can compare a map with what
the running game server reports without knowing the game's history. The number stays for changes
of the basic structure (a key changing meaning); new optional content only adds a feature name.
Rule for new content: add the name to `MapFeatures.KNOWN`, make `MapFeatures.used` detect it and
list it in the table above. Content the generator only writes as ordinary keys (streets, terrain,
water) needs no feature of its own.

**Server and guests:** the game server puts into its map reference (`karte` in the info answer and
in `willkommen`) `format: {version, braucht}` of its map and `kann: {version, merkmale}` of its own
build; it also reports `kartenformat: {version, merkmale}` in its `messwerte` to the admin service.
A guest checks `format` before downloading (`JoinProbe`) and on `willkommen` (`GameClient`) and
ends with `Der Server spielt eine neuere Karte. …` plus the message above instead of loading a
different world. The admin service refuses uploading and choosing a map the running game server
can't load (once it has reported `kartenformat`).
