# Map server (MCP)

`nivo-map-mcp` lets an AI client build Nivo City maps: it creates, edits, checks and previews
`karte.json` files through the Model Context Protocol. It is a small program that speaks JSON-RPC
over stdin/stdout. It opens no network port, and the game does not have to run. It can also work
on the map that is open in the running editor (see "Live connection").

## Setup

Build once (needs Rust):

```bash
cd native/map_mcp && cargo build --release
```

The program is then `native/rust/target/map_mcp/release/nivo-map-mcp`.
Register it in the client, for example in a `.mcp.json`; use absolute paths:

```json
{
  "mcpServers": {
    "nivo-map": {
      "command": "/path/to/nivo-city/native/rust/target/map_mcp/release/nivo-map-mcp",
      "args": ["--game-dir", "/path/to/nivo-city"]
    }
  }
}
```

| Option | Environment | Meaning |
|---|---|---|
| `--maps-dir <dir>` | `NIVO_MAPS_DIR` | Player maps. Default: `user://karten` of the game on this system. |
| `--game-dir <dir>` | `NIVO_GAME_DIR` | Game folder; only needed to list and copy the bundled maps. |

## Sample flow

"Build a small harbour town with a bridge" becomes calls like these:

1. `map_create` `{"name": "Testhafen", "map": "testhafen", "size_km": 1, "seed": 7}` (`size_km`: 1, 2, 3 or 5; 5 is 5 × 5 km)
2. `terrain_generate` `{"map": "testhafen", "template": 3, "stadt": 380}`
3. `street_grid` `{"map": "testhafen", "area": {"x0": -200, "z0": -150, "x1": 200, "z1": 150}, "spacing": 100, "border_class": "MAIN"}`
4. `street_add` `{"map": "testhafen", "points": [[-60, 240], [70, 240], [130, 240], [260, 240]], "heights": [0, 8, 8, 0]}`
5. `houses_along_street` `{"map": "testhafen", "max": 40}`, then `plants_scatter`
6. `player_start_set` `{"map": "testhafen", "x": 0, "z": 50}`
7. `map_check`, fix what it reports, `map_preview` to look at the result
8. `map_save`. The map now appears in the game's map list.

## Tools

| Group | Tools |
|---|---|
| Maps | `map_list`, `map_create`, `map_copy`, `map_open`, `map_save`, `map_undo` (also redo), `map_set` |
| Look | `catalog`, `map_overview`, `map_region`, `terrain_profile`, `street_network`, `map_check`, `map_preview` (PNG) |
| Terrain, water | `terrain_generate`, `terrain_from_file`, `terrain_brush`, `water_sea`, `water_river`, `water_lake`, `shore_wall`, `harbour_basin`, `dam`, `waterfall`, `water_remove` |
| Streets | `street_add`, `street_curve`, `street_grid`, `street_change`, `street_node_move`, `street_remove`, `roundabout_add`, `roundabout_remove` |
| Things | `houses_place`, `houses_along_street`, `zone_fill`, `plants_place`, `plants_scatter`, `plants_grow`, `green_area_add`, `furniture_place`, `furniture_along_street` |
| Places | `stop_add`, `player_start_set`, `player_start_choose`, `zone_add`, `place_add`, `party_ship_moor` |
| Subway | `metro_station_add`, `metro_station_change`, `metro_track_add`, `metro_line_set`, `metro_remove`, `metro_info` |
| Change | `items_change` (move, turn, rename, retype any placed thing), `items_remove`, `map_options` |

Coordinates are metres (x east, z south, y up), rotations are degrees. `tools/list` returns the
full schemas.

**Changing instead of removing:** `items_change` and `items_remove` find things by `index` (as
listed by `map_region`), by a point or area, or take `all`. `street_change` retypes or renames
segments; `street_node_move` moves a junction with all its streets, and dropped on another street
or node it joins them.

**Single houses:** `houses_place` answers for each house what is wrong with its place (roadway,
sidewalk, water, overlap, ground rising more than 2.5 m under it, edge of the map). It is placed
all the same, unless `skip_bad` is set.

**Heights:** `terrain_brush` with `ramp` climbs evenly along the whole line, also around hairpins.
`map_preview` draws contour lines (`heights: false` leaves them out).

**Street heights** follow the street tools of the editor. Without `heights` a street follows the
terrain. With `heights` (metres above or below the terrain per point, `null` for a point that only
shapes the course) it runs evenly from one height to the next. The construction follows from the
height: embankment, bridge or tunnel; `bauart` forces one kind for the whole street. Crossings with
at least 5 m between the streets pass over or under, the others become junctions. A street that is
too steep for its class or too low over water is refused with the reason.

**Subway:** `metro_station_add` snaps a station to a street axis, connects it to the nearest station
and extends the line, so three calls make a line of three stations. `metro_track_add` connects two
stations by hand, also through given points and depths. Tracks dive below water and valleys by
themselves. A step that brings a new error (too steep, curve too tight, house, roadway, water or
another room below the ground in the way) is refused with the German text of the map check, and for
stations with the nearest place that fits. Removing is never refused; the answer lists what is left
open. Stairs come up 9.4 m beside the axis, which fits the sidewalk of a `MAIN` street or open ground.

## Editor and server compared

| Editor | Server | |
|---|---|---|
| New, open, copy, save, undo | `map_*` | same |
| Name, seed, size | `map_create`, `map_set` | not on `@editor`: they belong to the file |
| Map settings (time, weather, season, border) | `map_options` | same values and rules |
| Terrain generator | `terrain_generate` | same Rust code |
| (none) | `terrain_from_file` | only here: raw height field from a file in the folder of the map, for landscapes made with other programs |
| All terrain brushes, ground types | `terrain_brush` | same kernels; a stroke is a list of points |
| Sea, river, lake | `water_sea`, `water_river`, `water_lake` | same |
| Shore wall, quay, basin, dam, waterfall | `shore_wall`, `harbour_basin`, `dam`, `waterfall` | same rules |
| Streets, grid, heights, bridge, tunnel, track | `street_add`, `street_grid` | same rules |
| Curve tool | `street_curve` | same exact arcs (`alignment`) and smallest radii |
| Tunnel portal style | `street_change` (`portal`) | same |
| Budget bar | `map_overview`, `map_check` (`budget`) | same limits; counts placed houses, not the generated ones of the bundled city |
| Change type, move junction | `street_change`, `street_node_move` | same |
| (none) | `roundabout_add` | only here: builds the ring the game knows from round squares |
| Houses, swap | `houses_place`, `houses_along_street`, `items_change` | same snapping |
| Fill district | `zone_fill` | works on zones instead of painted blocks |
| Paint zones | `zone_add`, `items_change` | outline instead of a brush |
| Plants, scatter, areas, natural growth | `plants_*`, `green_area_add` | same growth rules |
| Street furniture | `furniture_place`, `furniture_along_street` | same snapping, plus whole rows |
| Shops, car parks, missions, no-go areas | `place_add` | same |
| Stops, player starts | `stop_add`, `player_start_*` | same |
| Demolish | `items_remove`, `street_remove`, `water_remove` | same |
| Check, preview | `map_check`, `map_preview` | the check is the same Rust code |

Left out on purpose:

- **Traffic lights** cannot be placed in the editor either: the game puts them at every junction of
  larger streets by itself. The way to get one is the street class (`street_change`).
- **Painted districts** (`viertel`) are the older form of zones; zones with a style do the same.
- **Free props** (`props`) come from the Godot plugin and have no tool in the editor. Only the party
  ship among them can be placed here (`party_ship_moor`, which looks for a bank with enough water).
- **Publishing**, older versions and test runs stay with the player.

## Live connection to the editor

The switch "KI aus / wartet / verbunden" in the top bar of the map editor (also key F6, or
"Karte" > "KI-Verbindung …" with the gamepad) opens a dialog. It says what the AI may do, copies the
client setup to the clipboard and turns the connection on. From then on every tool also takes
the map id `@editor`: the map that is open there. Changes show up at once, each one is a single step
of the editor's own history (Ctrl+Z), and the player can go on building meanwhile: the server reads
the map again before every call and never overwrites a newer state.

- Off by default and off again after quitting the game. Loading another map keeps it on.
- The editor listens on 127.0.0.1 only, on a free port. Port and a random token are written to
  `map_live.json` next to the maps folder, readable by the same user only, and removed when the
  connection is switched off. Requests without the token get no answer.
- A change is checked like a map file from disk. Name, seed, size and grade limits (`map_set`) stay
  with the editor.
- `map_undo` runs the editor's undo or redo. `map_save` lets the editor save its map; a map without a
  file of its own (the bundled one) first needs "Speichern unter".
- While the editor is busy (terrain, block filling, mouse button held) the server waits up to 30 s.

### Watching

- The panel "Was die KI gerade tut" beside the tool rail lists the last steps with what they changed.
- "Kamera folgt" takes the camera to each building site. It rests for 6 s after the player moved
  the view and can be switched off.
- New houses appear one after another, other new things get a ring of light. This is only the
  picture; the map itself is complete at once, so saving and undo are never half done.
- **Pause** (Shift+F6): the server waits up to 40 s, then tells the AI to try again later.
  **Stopp**: every change is refused until "Weiter". Looking at the map stays possible.
- **Alles zurücknehmen** restores the map as it was before the first change of the AI, as one step
  that Ctrl+Z brings back, and stops the AI. If the player built in between, it asks first, because
  those steps go too.

### Why not in play mode

Changes are refused while playing. The map data would allow it, but the running game keeps its own
copies: lanes, cars and citizens on their way, parked cars, walls for collision, interiors and, in
multiplayer, the server's state. Each change would have to rebuild traffic and citizens, which
makes everyone start anew and can put a house on the player. For a look around, the preview (F5)
starts and ends within the editor.

Editor side: `src/build/live` (`MapLive` is the socket, `MapLiveDesk` answers, `MapLiveLog` keeps
what happened, `MapLiveShow` lets the player watch, `MapLiveControls` has the actions). Server side:
`native/map_mcp/src/live.rs`. One request per connection, one line of JSON each way. Requests carry
the tool, its place and the client's name for the panel. While it runs, the server says hello every
4 s; the switch shows "verbunden" as long as it hears that. A new tool needs German words in
`map_live_words.gd` (a test checks it).

## Safety

- Writes only `karte.json` and `vorschau.png` in `<maps folder>/<id>/`. Ids are limited to
  `[a-zA-Z0-9_-]{1,40}`; links that lead out of the maps folder are refused.
- Bundled maps can be copied but never changed.
- Nothing is written before `map_save`. Every change can be undone (20 steps).
- `map_save` refuses if the file changed since it was opened, for example because it was saved in
  the editor meanwhile. The editor does not notice changes to a map file: to work on the map that is
  open there, use the live connection.

## How it stays in step with the game

- Map check, terrain generator, water, street profiles, crossings, construction kinds, splitting a
  street (`street_cut`) and placing a house at a street (`house_snap`) are the game's own Rust files from `native/rust/src`, compiled in with `#[path]`. They must stay free of
  Godot types.
- The subway (`metro`, `underground`) is shared as well: `metro/site.rs` holds what surrounds it
  (ground, streets, water, houses), `metro/check.rs` the rules, `metro/words.rs` the German texts.
- Street classes, building models, plants, limits and check texts come from
  `native/map_mcp/data/catalog.json`, exported from the game tables. After changing those, run
  `tools/map_mcp/run_godot_checks.sh export` and rebuild. `test_map_mcp.gd` fails when it is stale.
- What a new street joins (`street_snap`), rows of houses and the check "house on a street" are this
  crate's own tools on top of those rules.

## Tests

- `tools/map_mcp/check.sh`: rustfmt, clippy, unit tests and an end-to-end test that builds a town
  over MCP. `check.sh update` rewrites the sample map `tests/data/map_mcp_sample/karte.json`.
  `tools/check.sh` runs it too.
- `tests/unit/test_map_live.gd`: editor side of the live connection. The window run
  `tools/dev/abnahme/map_live_run.gd` lets the built server build a town in the open editor, uses
  pause, stop and take-back with real mouse, keyboard and gamepad input, loads the saved map from
  disk and drives through it.
- `tools/map_mcp/run_godot_checks.sh`: loads that map in the game and checks it there.
