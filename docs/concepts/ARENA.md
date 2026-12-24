# Concert arena

A hall for about 1,800 visible people that stands in the city and is entered without a loading
screen. Every evening there is a concert; all players see the same bands and the same audience.

## Place

A map prop `{"typ": "konzertarena", "x", "z", "rot"}` marks the middle of the hall's floor; with
`rot` 0 the forecourt lies towards -z. The lot is 132 × 170 m (`Arena.LOT`) and has to be free of
streets and houses and level at height 0: the hall is put up before the terrain of an editor map
is there, so higher ground would show above its floors (`arena_probe.gd menue` checks this). Without the prop or without the model
`assets/models/arena/konzertarena.glb` there is no arena.

## What the model carries

| Node or list | Use |
|---|---|
| `arena_<section>` | drawn while the camera needs it (`ArenaHall.show_for`) |
| `arena_huelle_fern`, `arena_bogen_fern` | stand in from 160 m |
| `arena_<section>_kollision-colonly` | floors and walls for the player; ramps instead of steps |
| `led_aussen_*`, `led_platz_*`, `led_*` | LED walls outside, on the forecourt, inside; UV 0 to 1 |
| `led_json` at the root | which picture each LED wall shows: `led_`, `cover_` or `plakat_` |
| `einrichtung_json` at the root | seats and furniture, see below |
| `plaetze_json` at the root | seats, Blender axes, z = height of the seat; the audience takes those of stands and boxes |
| `licht_json` at the root | real lights with their section |
| material `vx_kachel_<name>` | shared surface, linked by `tools/dev/labels.py`; 1 UV = 1 tile |

`ArenaLight` adds a few wide lamps to hall and foyer and small ones to the dressing rooms and the
stairs at the sides, so ways and faces can be seen. The hall's part
is up while people come and go and goes down to `SHOW_LEVEL` while a band plays (`level`).

On the lot the player walks on the collision of the hall (`InteriorBody`), like inside a house.
Cars and pedestrians are kept out by the outline of the building (`Arena.OUTLINE`), also on the
server.

## Furniture

The model carries no furniture, only the list (`HouseList`), which `ArenaFurnishing` sorts:

- **Seats** of the stands: `ArenaSeats`, 8 blocks with a coarse stage, no collision.
- **Lanes at the entrance**: shown with the forecourt.
- **Trusses that come down** with their chain hoists: one node per row of lamps
  (`ArenaHall.trusses`), moved by `lower_trusses(0..1)`.
- **Everything else**: `HouseFurniture`, as in every house, but one node per area (backstage, each
  floor), because it lights only a limited number of lamps at a time.

Players sit down like in other houses (`HouseSeats`); whoever of the audience sits there makes room.
Server and players read the places from `resources/world/arena_plaetze.json`. After a new model:
`tools/dev/arena_plaetze.gd`.

`ArenaFinish` adds what the model lacks: railing at the top of the outer stairs in the foyer, and a
plain wall in the dressing rooms.

## Programme

`native/rust/src/arena/programme.rs`, worked out from the clock and the place alone:

| Hour | |
|---|---|
| 6 to 16 | walls outside go through all bands |
| from 16 | walls outside announce the main band of the evening |
| 19 | doors open, the hall fills |
| 20 | support act, on the screens inside |
| 21 | main band |
| 24 to 0:45 | the hall empties |

Every band is the main band once in eight evenings, never twice in a row. The bands are invented and
never credited for a track that exists. Pictures: `assets/textures/konzert`, four layers per LED
wall, moved slowly by `band_wall.gdshader`; nothing flashes.

## Audience

`audience.rs` places people on the floor (kept free: catwalk, stages, desks, ways in) and on the
seats. At most 500, 1,000, 1,500 or 1,800 people by light quality. The nearest 3 to 10 of them are
full figures (`NightFigure`), all others one MultiMesh of 72 triangles per person whose shader does
the moves. The audience only runs while the camera is inside.

`tools/dev/npc/arena_probe.gd` takes pictures and frame times and walks a player in.
