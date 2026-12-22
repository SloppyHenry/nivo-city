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

1. `map_create` `{"name": "Testhafen", "map": "testhafen", "size_km": 1, "seed": 7}`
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
| Terrain, water | `terrain_generate`, `terrain_brush`, `water_sea`, `water_river`, `water_lake`, `water_remove` |
| Streets | `street_add`, `street_grid`, `street_remove` |
| Things | `houses_place`, `houses_along_street`, `plants_place`, `plants_scatter`, `green_area_add`, `items_remove` |
| Places | `stop_add`, `player_start_set`, `zone_add`, `place_add` |

Coordinates are metres (x east, z south, y up), rotations are degrees. `tools/list` returns the
full schemas.

**Street heights** follow the street tools of the editor. Without `heights` a street follows the
terrain. With `heights` (metres above or below the terrain per point, `null` for a point that only
shapes the course) it runs evenly from one height to the next. The construction follows from the
height: embankment, bridge or tunnel; `bauart` forces one kind for the whole street. Crossings with
at least 5 m between the streets pass over or under, the others become junctions. A street that is
too steep for its class or too low over water is refused with the reason.

## Live connection to the editor

In the map editor switch on "Karte" > "KI-Verbindung an/aus". From then on every tool also takes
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
  In play mode changes are refused.

Editor side: `src/build/live` (`MapLive` is the socket, `MapLiveDesk` answers). Server side:
`native/map_mcp/src/live.rs`. One request per connection, one line of JSON each way.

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
  `tools/dev/abnahme/map_live_run.gd` lets the built server work in the open editor.
- `tools/map_mcp/run_godot_checks.sh`: loads that map in the game and checks it there.
