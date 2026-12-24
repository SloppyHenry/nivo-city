# Build mode: the world editor in the game

The world editor is a **main feature of the game**. Players create their own maps in it and then
play on them. So it is not a developer tool but a game mode with the same demands on controls,
speed and stability as driving around.

## 1. Why inside the game

An earlier browser-based editor imitated the game and had to ask Godot for every real answer:
about 48 s until building outlines appeared, about 10 s for every "check" after a street change,
streets drawn as thin lines without width, buildings shown as plain boxes, and logic duplicated in
JavaScript and GDScript. However much the surface was polished, it stayed slow and inaccurate.

| Option | Plus | Minus |
|---|---|---|
| Browser editor | fast UI | players have no browser server; imitation and waiting times stay |
| Godot editor plugin (`@tool`, `EditorPlugin`) | real scene in the Godot editor | not available in the shipped game |
| **Build mode in the game** (chosen) | same scene, same meshes, same light; toggle build ↔ play with a key; one code path | UI built in Godot; rebuilding must be fast and local |

## 2. View: the real 3D city plus a 2D plan

Because the build mode runs in the same scene, you see **the city as it really looks** while
building: real GLB buildings, street meshes, light, neon, fog. Like in Cities: Skylines, you build
in the 3D view, tools show previews directly in the world, and **info views** color the world by
topic.

- **3D view (main view):** free tilted camera (pan, mouse wheel from 25 to 900 m height, Q/E to
  rotate), smooth travel to a place. Pedestrians and traffic pause in build mode, which frees up
  performance.
- **Previews in the world:** a street being dragged is already the real mesh (same build code, only
  the tile), semi-transparent; houses and trees that have to make way glow red; new houses appear as
  ghosts in place; curve radius, length and slope are labeled at the cursor.
- **Ground overlays:** district grid, brush circle, guides and contour lines as one overlay texture
  in the ground shader instead of many decals.
- **Info views:** districts, heights, water, performance budget per tile, later traffic. Implemented
  as a global shader parameter that tints the world.
- **2D plan (extra, Tab):** a top-down view for overview and precise drawing across the whole map,
  drawn directly from the network data. The same tools work in both views; the plan also serves as
  a minimap.
- **Picking:** mouse ray against the height map (no physics), buildings and trees through a grid
  index instead of thousands of collision bodies.
- **Pixel look:** the build mode uses the normal pixel rendering; labels and grids sit on top as UI
  so they stay sharp.
- **Whole map in 3D:** from the high build camera you see more than the normal view distances. A
  **far level per tile** (merged blocks with window light, HLOD) keeps the draw calls in budget.

## 3. Maps as game content

- **Main menu:** play (pick a map) · build (pick a map or create one) · settings.
- **New map:** name, size (1 / 2 / 3 km; 3 km is about Nivo), terrain template with preview,
  seed, start with "empty land", "main axes" or "Nivo as a template".
- **Storage:** `user://karten/<name>/` with `karte.json` (network, buildings, plants, places,
  settings) and optional images. **Data only, no code**, so maps from others can be loaded safely.
  The format is versioned ([MAP_FORMAT.md](../tech/MAP_FORMAT.md)).
- **Autosave** every few minutes and when switching to play.
- **"Ready to play?"** before playing: connected network, dead ends, enough houses, player start,
  **performance budget in %** (buildings, plants, lights against the budgets). Hard errors block,
  warnings do not.
- **Sharing** as one file (zip), later a workshop or list in the game.
- **Gamepad controls** from the start (radial menu for tools, cursor with snapping).

## 4. Data model: the network is the source

- Nodes (id, x, z, height) and segments (id, a, b, Bézier control point or straight, type, one-way,
  bridge/tunnel). No override list.
- Buildings: a district map plus a list of placed and removed houses. Growing = `BuildingFiller`
  along the street front, with a seed, so it is reproducible.

## 5. Tools

**Streets like in Cities: Skylines:** straight (chained), curve (start · direction · end, the next
curve continues tangentially), grid, rebuild. Full-width preview, snapping to nodes, streets,
guides, 15° angles and 8 m lengths. At the cursor: length, radius, slope, new junctions, bridge
length, houses that make way. Junctions appear by themselves, streets over water become bridges, the
strip is leveled.

**Districts and houses:** paint districts and houses grow; `N` rerolls a block; place single houses
from the catalogue (they snap to the street, `E` rotates, `Alt` places freely); hovering a house
shows the real model.

**Greenery:**
- **Single** (`1`): place one plant like a house; the ghost turns red when there is no room.
  Signs without a foot (`PropModels.WALL`) snap to the nearest house wall instead: `R` changes
  their height (`Shift+R` in small steps), `Alt` places freely. They go when the house goes.
- **Brush** (`2`): fills up to the set **density** (0.1–4 plants per 100 m²), never denser;
  painting over an area again does not make it fuller.
- **Variety** (0–100): 0 = only the main species at the same size; 100 = all chosen species equally
  often, size ±35 %. Add species to the mix with Shift+click.
- **Mixes** as presets: park, forest, neon garden, meadow.
- **Remove** (`3` or Shift+drag). Trees, bushes and flowers use the real models.

**Terrain:** raise, lower, smooth, flatten, plus the **generator** (`5`, see 6). Demolition clears
everything.

## 6. Terrain generator

Since players build maps in the game, no external program may be required. A small generator of our
own is enough and knows about the city:

- **Templates:** flat with canal, river valley, coastal city, hill city, mountain basin, river
  delta (with preview). Each template can also be placed under an existing city.
- **Sliders:** relief, roughness, river, sea, **city area** (a flat, buildable core), terraces
  (pixel steps that fit the voxel look), weathering (simple erosion); **reroll** (`N`) = new seed.
- **Behavior:** streets stay and re-level themselves, over new water they become bridges, houses in
  water disappear. Everything can be undone.
- **Import/export** of a 16-bit height map for anyone who wants to work with external tools (e.g.
  Gaea, World Machine) or real elevation data.
- Then shape by hand with the brushes.

The height map is the source: a `GroundHeight` subclass reads it, and everything else keeps asking
`height_at()` only.

## 7. The default map: Nivo (folder `neontal`)

The bundled map is Nivo, about 2.9 × 1.9 km including its outer areas:

- **Core** 904 × 904 m with eight districts and a canal on the northern edge.
- **Outside:** five areas with organic outlines (Velahafen, Industrie Ost, Blechviertel,
  Brückenviertel, Südstadt) and the A1 highway.
- About 300 nodes, 445 edges, 55 km of streets, 12 rail lines, 11 plazas.
- Terrain: flat core, gentle hills towards the outer areas, canal and river as real water.

**Map sizes for new maps:** 1 km, 2 km (default), 3 km (like Nivo). Budgets per size are
calibrated on Nivo; 3 km is the upper limit.

## 8. Performance target

Under **50 ms** for a visible result per action: the network is split into tiles (e.g. 128 m) and
only affected tiles are rebuilt (including their far level). Computation runs in the
`WorkerThreadPool`, meshes are attached on the main thread.

## 9. Ideas for later

**Streets and traffic**
- One-way streets, lane count, turn lanes; roundabouts; heights (bridge, ramp, tunnel).
- **Junction editor:** traffic lights yes/no, zebra crossing per arm, right of way, turn
  restrictions.
- Parking, bus stops, bus and tram lines, rails and stations, footpaths, stairs, plazas.
- Traffic and pedestrian density per district.

**Water and terrain**
- Paint rivers, lakes and canals (with flow direction), quay walls or embankments, beaches.

**Buildings and character**
- District sliders: density, height (min/max), age, neon share; landmarks.
- Per house: variant, facade color from `NeonPalette`, rooftop sign, neon sign with custom text.
- Stamps: save your own blocks and place them again; mirroring.
- Select, move, copy and rotate anything; multi-select with a rectangle.

**Light and mood**
- Weather (rain, fog), moonlight; street light style per district (warm, cool, sodium).
- Billboards and chaser lights; color scheme of the map as a palette variant.
- Music and ambience per district.

**Game content**
- Waypoints, checkpoints, race tracks, delivery jobs, collectibles (later a mission editor).
- Camera paths (e.g. for the map's main menu), photo spots.

**Later**
- Sharing and downloading maps in the game, ratings.
- Random city: generator for terrain **and** network as a starting point ("surprise me").
