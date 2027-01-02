# Enterable interiors

Every house in the city can be entered, as can your own apartment. Industrial structures
(tanks, cranes, chimneys, yards, platforms; `InteriorSites.NOT_HOUSES`) are not houses.
Game idea: [GAME_CONCEPT.md](GAME_CONCEPT.md) (apartment as a hub, shops, police station, court
and prison as places).

## 1. Assets

The interior packages (gastro, justice, living, furniture) live under
`assets/models/innen/<package>/`, not directly under `assets/models/`, so the build mode's building
catalogue (which scans one folder level) does not list furniture and apartments as buildings.

Enterable buildings come from Blender with separate meshes `<name>_aussen`, `<name>_innen` and
`<name>_fern` (root extra `aufteilung="aussen_innen"`). The city drops `_innen` when loading
(`BuildingAssets.SKIP`, `CityBuildings._instance`).

Measured on the GLBs (Godot import, near triangles):

| Model | Footprint | Floors | outside | inside | Lights | Doors |
|---|---|---|---|---|---|---|
| `innen/gastro/pommesbude` | 11 × 9 m | 1 | 1,462 | 906 | 3 omni | `tuer_bude`, hatch |
| `innen/justiz/polizeiwache` | 19 × 16 m | 1 | 1,972 | 3,672 | omni per room | `tuer_eingang_l/_r`, 4 cells, roller door |
| `innen/justiz/zellenblock` | – | 3 levels | – | ≈ 11,500 | – | 72 barred doors |
| `hochhaeuser/mt_wohn` | 14 × 18 m | 29 | 28,822 | **54,774** | 1 per hallway and floor | entrance l/r, apartment doors, 2 elevators with `halte_z_m` |
| `innen/wohnen/einzimmer` | 5 × 7 m | – | – | 532 (inside only) | slots | opening `tueren_json` |

- All floors of a tower are in **one** `_innen` mesh (floor height `etagenhoehe_m` = 3 m, floor of
  each level at `n · 3 + 0.25`).
- Root extras provide `etagen`, `aufzuege` (cabin, position, stop heights), `raeume` (`etage`,
  `typ`, rectangle, `boden_z`), `eingang` (`vorn`), `nutzung`, `dienst`, and `dach_offen` for
  ruins: no lid above the top storey, so scaffolds lead out through the broken roof.
  `strom_aus`: no power, screens and lamps of the furniture stay dark.
- Door leaves have no translation in the GLB (their hinge sits at the origin), so door positions
  cannot be read from the door nodes. Instead, openings are detected in the outer shell (section 4)
  and stored as data.
- Apartments are pure interiors without a facade, on a 1 m grid, with slots for lights and walls.

## 2. Approach: a mix

| Place | Kind | How it works |
|---|---|---|
| **Ground floor** (shops, restaurants, police station, lobbies) | **seamless** | When the figure gets close to a door (≤ 25 m, roughly facing it), a background thread loads the GLB and floor 0 (`ResourceLoader.load_threaded_request`, then slicing and collision in the `WorkerThreadPool`). Once ready, `_innen` appears in place; the city's outer shell stays, and you walk in without a loading screen. Inside: interior lights on, the camera's spring arm moves in close to walls. More than 35 m away: released after 5 s. |
| **Upper floors** of towers | **elevator** | Interacting in the cabin closes the doors (floor selection). The target floor is built in the background; the doors open on the new floor after at least 1 s of travel and only once it is ready. Never more than one floor in the tree. |
| **Special places**: prison, courtroom, own apartment | **instance with a fade** | Door → fade (0.2 s, loading in the background) → separate place below the map (`y = −400 m`, one spot per instance) with its outer shell → fade in. The city is hidden and throttled meanwhile. |

Common to all: floor data (partial meshes, trimesh shapes, light list) is **always** built on a
background thread; the main thread only attaches finished resources to nodes. A small LRU cache
keeps the last 4 floors (models included). From outside only the existing window glow of the shell
is visible; a loaded ground floor can be seen through doors and shop windows.

**Goal:** no stutter when entering: no frame over 33 ms when approaching, walking in, riding the
elevator or at a fade. Two seamless ground floors at most are loaded at once, one after the
other, never a whole tower (55k). Buildings are found through a 40 m grid.

Mesh data only exists in graphics memory. `InteriorReader` copies it back on the main thread with
a budget of 3 ms per frame; reading it from the worker thread piles up in single frames.

## 3. Floors

- The `_innen` mesh (and for collision the outer shell) is sliced into floors: a triangle belongs to
  a floor if it touches the height band `[n · floor height, (n+1) · floor height]` (so continuous
  shaft walls belong to every floor). About 3,000 triangles per floor of an `mt_wohn`.
- **Elevator = floor selection** (position from `aufzuege`). The cabin floor is a collision plate,
  otherwise the shaft would be a hole.
- **Stairwells** between floors are not walkable. Buildings with inner stairs (restaurant, cell
  block) count as one floor (`ganz: true`).
- Inside, the outer shell is only drawn in instances; for seamless rooms and elevators it already
  stands as a city building and only serves as collision.

## 4. Which buildings can be entered: data

Two files, one entry per model (`group/model`): `resources/interiors/gebaeude.json` is generated
for all house models of the city (`tools/dev/innenraum/gebaeude_katalog.gd`), and the hand-written
`resources/interiors/innenraeume.json` overrides it:

```json
{"innen/gastro/pommesbude": {"art": "laden", "ganz": true,
  "tueren": [{"name": "bude", "x": 3.3, "z": 4.6, "richtung": [0, 1]}]}}
```

- Only listed models can be entered.
- Models without a usable interior of their own have `erzeugt`: floors are generated from the
  footprint (`rect`, `etagen`, 3.2 m each) with an entrance room, corridor, rooms and a lift. The
  layout and furniture placement are computed in Rust (`native/rust/src/interior/`).
- What a house is (shop, home, special building) stands in `native/rust/src/hausart/hausarten.json`
  only. Shops and restaurants without furniture of their own get counters, tables and shelves.
  Houses with a sales room are furnished by their shop instead ([SHOPPING.md](SHOPPING.md)).
- Doors recessed behind the facade have a `tiefe` (depth) that is kept clear.
- The generator holds manual corrections (`FIXED_DOORS`, `PORCHES`); run it again after
  changing models.
- `art`, only for places that are no house of the city (else from `hausarten.json`): `laden` (shop), `lokal` (restaurant), `dienst` (police station, court, bank), `wohnhaus`
  (apartment building), `wohnung` (apartment), `gefaengnis` (prison). Jobs and shops attach here.
- `tueren`: position in the model (Godot local, center of the opening at floor level), `richtung`
  pointing outwards (xz). Generated by `tools/dev/innenraum/innenraum_tueren.gd`, which looks for
  openings in the outer shell at 1 m height (gap ≥ 0.9 m without geometry); can be checked and
  corrected by hand.
- `stock_start`: floor on entering (default 0). `ganz`: do not slice into floors.
- `hof`: the outline takes in open ground (drive-through of a hospital, ground before a garage).
  At street level only the rooms of the model's list count as inside. The generator sets it for
  models that name their doors one by one; those get all their doors, on any side.
- Houses that no list of the planner knows, because only a map places them, are in
  `InteriorSites.BY_MAP`. `tools/dev/innenraum/raum_probe.gd` checks on foot that every room of an
  authored house can be reached, empty and furnished.

## 5. Collision inside

A `ConcavePolygonShape3D` in a `StaticBody3D` (layer 1, like the world) built from the voxel meshes
of the current floor, inside **and** outer shell, so outer walls and windows hold. Door leaves are
treated as open. Elevator shafts get a floor plate on the current floor. Budget: at most 20 ms to
build per floor.

Furniture from the list of a house (`HouseFurniture`) blocks with its own boxes. Whether every
room can still be walked to, and every place taken, is checked by
`tools/dev/innenraum/moebel_wege.gd` (headless, all pubs and clubs, `haeuser` for all open houses
that are sold whole, or the given houses).

On a slope a house stands on the lowest point of its ground. `HouseGroundRooms` takes the drawn
terrain out of the rooms on the ground floor (`zimmer` in `building_meta.json`, from `raeume` of the
model) wherever it lies above their floor; the heights of the terrain stay as they are.

## 6. Light inside (always night)

- The `OmniLight3D` from the GLB, but only those of the current floor (by height); shadows off, at
  most 8. They come in Blender watts (energy ≈ 3,000, range 4,096 m) and are normalized to energy
  0.8 and range 6 m (color kept).
- Base light: one faint warm fill omni per room from `raeume` (`NeonPalette.LAMP_WARM`, energy
  0.4), so unlit corners are not black. Glowing materials (`vx_neon_*`, `vx_glaslicht_*`) stay
  emissive; the city's glow still applies.
- Apartments: light via `licht_slots_json` (center of the ceiling).

## 7. Multiplayer

- Per player the server only knows `ort = {"gebaeude": "<place id>", "stock": n}`, or empty
  (outside). In seamless rooms the client reports the change when walking through the door.
  `<place id>` identifies the building on the map (model + position); apartments use
  `wohnung:<player id>`.
- Requests `betreten` / `verlassen` / `stock_waehlen`; the server checks the distance to the door
  (≤ 3 m) and that the model can be entered, and answers with the new place.
- `mitspieler` only contains players at the **same place** (from outside you do not see anyone
  inside, and vice versa). Positions inside are world coordinates; on a change the server resets
  the movement budget (jumping to the door is intended).

## 8. Your apartment

A special place with a fade, from `innen/wohnen/<type>` with a furniture grid from `raster_m` and
`zellen_json`. Furniture is stored in the save as a list `{teil, zelle, drehung}`. A furniture
editor will follow (same idea as the build mode).

**Controls of the furniture.** Doors swing, drawers slide, taps run, hob plates and ovens glow,
devices turn, toilets flush. Which controls a piece has is read from its model by
`tools/dev/furniture_parts.py` (`native/rust/src/leben/moebel_teile.json`; run it after changing
models, `--check` reports a stale list). The server keeps in `teile` of the home state only the
controls that stand differently from the model, so everyone in the home sees the same. Looking at
a control chooses it (small dot, prompt with its name); R (R3 on the pad) goes on to the next one,
for controls lying close together. A mirror beside the piece is one of the choices. A fridge gives
its snack only while its door is open. Showers and tubs hold one player each; stepping out turns
the shower off, a tub stays full until it is drained. F is for what the figure stands before and
looks at: beside the door that may be the light switch, the car picture or the pet notice
(`HomeUseAim.waits`).

**Light switches.** Beside the entrance of the own apartment hangs a switch (uid `eingang`), five
more kinds can be put up in the furnishing editor. A switch works for its room (the areas between
own walls): all lamps in it and the room's own light. Dark rooms are listed in `dunkel`; the
switch then shows a small orientation light.

**Things in and on furniture.** Dishes, food, tools and laundry (`assets/models/innen/haushalt`,
names `zb_*`) belong to a piece and never appear in the furnishing editor. Their places come from
the models too (`resources/interiors/moebel_zubehoer.json`). What lies behind a door or in a drawer
is drawn only while it is open, things beside a piece only where the floor is free.

These controls work in the own apartment, not yet in apartments bought in other buildings.

## 8a. Apartments in every building

Every door off the corridor of an upper floor is an apartment with a number plate (`floor.nr`).
Its address is `<house>#<floor>.<nr>` (house = `group/model@x,z`); everything else follows from
the address in Rust (`native/rust/src/interior/wohnung.rs`, `grundriss.rs`), so server and
client always agree:

- **Style by building group:** slums give small rooms (Kammer), old town and courtyards high
  ceilings (Altbau), towers compact cuts, houses generous rooms, skyscrapers open plans. The
  windows are those of the facade (section 8c).
- **Cut:** 1 to 4 rooms; a front band with bath, kitchen (sometimes open) and entrance, a cross
  hall, rooms along the windows. Door side, bath side and room widths vary per address. A test
  checks that every room of many cuts can be walked to.
- **Size:** the plan is at least as big as the real unit and usually bigger (otherwise most units
  would be tiny). It opens at the real door, turned like the unit, so the windows face the same
  street as the facade and show the real city. The building's city shell is hidden meanwhile.
- **Owners:** every apartment belongs to an NPC; three in four are rented out to an NPC tenant.
  A player can view it and buy it (`eigentum.rs`): the tenant stays and pays rent per hour
  (settled when the server looks, like shifts). Own use gives the tenant notice
  (`FRIST`, 30 min), then the owner can move in. Owners can rent out again (a new NPC moves in)
  or sell (90 % of the price). One apartment belongs to at most one player (`FlatDesk`).
- **No apartments** in hotels, the hospital, town halls and the Broadway blocks
  (`sonderbauten` in `hausart/hausarten.json`): their numbered rooms are not offered, sold or given to new players.
  Homes that players still have there move out by the rule in section 8b; if no other house on
  the map has room, the owner keeps the flat and its door.
- **Keys at a door:** F view / enter, E main action (buy, own use, rent out), R sell.
  Plates: cyan NPC, green yours, pink another player's.
- The own primary apartment (section 8) stays a place below the map, because its models are larger
  than a unit. Its real place in the city decides two things: the window panes show a picture
  taken there twice a second (`home_window.gd`: in front of the facade, at the height of the own
  floor), and the door leads into the hallway at the own apartment door (then elevator and house
  door), also after a game start at home. A house without hallways leads back to its street door.
  The model is loaded in the background while the figure stands at the door.

### Locks

`DoorDesk` (rules in Rust, `tuerschloss.rs`) decides per door and player. Locked are apartment
doors, the street door of a home that is sold whole, and in a shop house the door to the stairs;
shops and the stairwells of apartment houses are open. A door is open for its owner unless a tenant
lives there, for the player living there, for whoever may visit the owner, for viewing while it is for sale, and for a
while after `DoorDesk.open`: for one visitor somebody let in, or for everybody with a broken lock.
Coming in gives no right to furnish or sell.

`haus_stand` carries `schloss` `{zu, bis}` for the asking player; `DoorLocks` holds those doors
shut, and whoever is inside can always leave. The server refuses a movement into a locked house;
of a flat it only knows the floor, so there the door of the game is the lock. Opened doors are
saved as `tueren`.

The locks are off (`schloesser` in the admin's server settings): a locked door needs a bell first.

## 8b. Homes after a map change

A house id holds model and rounded place, so a shifted, replaced or removed house would leave
homes nobody can reach. When a world or save is loaded on its map, `HomeMove` hands all homes and
today's buildings to Rust (`leben/umzug.rs`); without changes nothing happens.

- **Which house:** the same model within 25 m (the house only moved), otherwise the nearest one
  with room; another kind of house counts as 300 m farther. Bought apartments keep floor and
  door if free, else the nearest free unit; whole houses go to whole houses. A house rebuilt
  under the same id only moves the units it no longer has.
- **Whole houses with rooms of their own** (model with `raeume` and `einrichtung_json`, sold whole,
  and on the list `FREIGEGEBEN` in `hausraeume.rs`; all others keep the generated plan):
  one walks in through the street door, everybody sees rooms and furniture. The owner furnishes
  every storey on its own with E (`HouseHome`, `HouseStage`); walls, floors and doors belong to the
  house. Storey `n` has the address `<house>#0.<storeys>+<n>` (ground floor without `+0`). Where
  furniture fits is in `hausraeume.json`: run `tools/dev/innenraum/haus_raeume.gd` after new models
  or furniture lists. A house that gets rooms of its own sends all furniture of its owner into the
  storage once, when the save is read (`hausraeume.rs`); two players: `tools/dev/haus/raeume_zwei.sh`.
- **What stays:** visiting rights, ratings, pets, tenant, price and rent (`Eigentum.wert` keeps
  the address they come from).
- **Furniture** (`leben/einpassen.rs`): keeps its place between the walls, else the nearest free
  spot, else the owner's storage, beyond its limits if it is full (`lager::einlagern_vom_umzug`, for
  everything the game itself clears away); own walls that no longer fit are paid back. A bought apartment is fitted when its owner walks in, because only the game
  knows how big it is built, also if just its plan changed.
- **Inner walls**: furniture keeps clear of them, in bought apartments (from the plan) and in the
  authored homes (`leben/wohnung_waende.rs`; new numbers there after a change of the model).
  Doorways and gaps broken into the authored walls are free. What stood in a wall before stays
  and blocks nothing, but cannot be moved to another spot inside a wall.
- **No fitting house:** the entry stays, the log says `FEHLER`, and a player who was inside stands
  in front of the nearest building. The next map with room solves it.
- The player gets one short text at the next login and as mail. The server keeps the world file
  from before the move as `welt.sqlite.vor_umzug_<date>`.

## 8c. Windows: inside like outside

Every window of a facade has its counterpart inside, with the same size, shape and bars, and a
balcony has a door. Rust reads the house models directly (`native/rust/src/interior/fassade/`):
each pane is sampled every 12.5 cm by rays from both sides. Indoors the game shows clear glass,
so bars in front of the pane are visible from both sides and are built only once.

- **Check** (`tools/dev/innenraum/fenster_pruefen.gd`, part of `tools/check.sh`): measures all
  house models and counts, per model, panes that are walled up (`zu`), partly covered (`teils`),
  only visible from inside (`nur_innen`) or without a room (`ohne_raum`), windows that look
  different (`groesse`, `form`, `sprossen`, `balkon_ohne_tuer`) and blocked entrances
  (`tuer_verstellt`). Only more defects than `tests/data/window_defects.json` knows are an error;
  a new model starts with none. The list holds a checksum of each file, so only new and
  changed models are measured (a whole city takes minutes, a tower alone up to three). The extra `blind_json` marks panes that are closed on purpose.
- **After changing a house model** run the tool, repair what it reports, then take over the new
  state with `-- schreiben`. This also writes the table below. Never raise the known counts just
  to pass the check.
- **Table** `resources/interiors/fenster.json`: the facade windows of all houses with homes, per
  storey and number of the home, already in the axes of its plan: wall (0 entrance, 1 x = width,
  2 back, 3 x = 0), from where to where as shares of the wall, sill, width and height in clear
  storey heights, bars, door, arch, frame (0 light, 1 dark, 2 wood). A window band that runs past
  several homes is divided among them. The table is built into the Rust library
  (`interior/ausblick.rs`), so **rebuild the library after writing it**.
- **Plans of the apartments** (`interior/wandfenster.rs`): a home keeps its size and rooms and
  gets the windows of its part of the facade: same wall, number, order, shape, bars and frame,
  all enlarged by the ratio of the clear heights. A window that would sit on an inner wall moves
  beside it, windows that would touch move apart, a band runs on behind inner walls. In front of
  a balcony there is a door; it stays shut. Buildings without any pane on the facade (container
  houses) keep the windows by style.
- **Furniture in front of windows** (`leben/einrichtung_fenster.rs`): only curtains may hang in
  front of a window. Pieces that covered a new window when the owner walks in move aside on their
  wall, else to another wall, else into the storage. What stands on the floor stays.

## 9. Code

`src/world/interiors/`:

| File | Job |
|---|---|
| `interior_catalog.gd` | Reads both catalog files, returns entries, validates fields |
| `interior_sites.gd`, `interior_city_scan.gd`, `interior_index.gd` | Which city buildings are houses, collects them, grid lookup |
| `interior_generated_model.gd`, `interior_boxes.gd` | Generated floors from the Rust layout |
| `interior_furniture.gd` | Furniture of shop floors |
| `interior_reader.gd` | Copies mesh data back within a frame budget |
| `interior_mesh.gd` | Takes `_innen`/`_aussen` from the GLB, slices floors (thread-safe) |
| `interior_model.gd` | Metadata of a model, builds floor data (meshes, shapes, lights), thread-safe |
| `interior_loader.gd` | Node: background loading (ResourceLoader thread + WorkerThreadPool), LRU cache |
| `interior_room.gd` | Node: attaches finished floor data (main thread work only), arrival, elevators |
| `door_finder.gd` | Finds door openings in the outer shell (tool, tests) |
| `interior_collision.gd` | Floor collision, door passage cut free, ramp onto the inner floor (thread-safe) |
| `interior_look.gd` | Interior materials (neon dimmed, windows clear), main thread only |
| `interior_lift.gd` | Visible cabin with sliding doors |
| `interior_streamer.gd` | The mix: preloading, releasing, `ride_lift`, `open_instance` |
| `interior_lift_panel.gd` | Button panel in the cabin, close-up view, key W (apartment) |
| `interior_game.gd` | Integration into the game (buildings from the city batches, figure, interaction, place) |
| `interior_body.gd` | The figure inside (sphere sliding along walls, ground by ray), camera in front of walls |
| `interior_city_shell.gd` | Switches one MultiMesh instance of the city shell off and back on |
| `interior_home.gd`, `home_place.gd` | Own apartment with a fade (data in `wohnungen.json`), its place in the city |
| `home_use.gd`, `home_use_pick.gd`, `home_use_choice.gd`, `home_use_aim.gd`, `home_use_look.gd` | Using furniture: nearest piece, its controls, the one in view or chosen with R / R3, prompt, poses |
| `home_parts.gd`, `home_lights.gd` | Moving and switched parts of a piece; light switches and dark rooms |
| `home_goods.gd`, `home_bath.gd` | Things in and on furniture; shower, tub and steam |
| `home_window.gd` | View out of the windows of the own apartment |
| `interior_flats.gd`, `flat_doors.gd`, `flat_info.gd`, `interior_flat_model.gd` | Apartments of all buildings: doors, plates, offer, entering at the real place |
| `src/game/server/flat_desk.gd` | Buying, own use, renting out, selling; who owns what in a house |
| `src/game/server/server_place.gd` | Checks the place per player, same place, own apartment |

Rule: never create or change materials on a thread (deadlocks with the main thread).

Test: `tools/dev/innenraum/innen_stadt.gd` walks into one building of every house model in the
real game (`--ohne-innen` for the baseline).

Elevator doors stay closed until the figure walks up to them or stands in the cabin (held
closed while riding). Revolving doors collide: the drum walls stand still, the four wings turn
with the wing mesh and push the figure along (`src/world/city/revolving_door_body.gd`).

Still open: a coarser city while inside (activity level); closed door leaves are walked through;
the stair core of the cozy models has no door yet (needs the Blender pipeline).
