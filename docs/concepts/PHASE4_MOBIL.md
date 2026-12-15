# Phase 4: electric car, charging and navigation

All rules live in Rust: battery and charging in `native/rust/src/leben/eauto.rs`, the road network,
routes, charging stations and the city map in `native/rust/src/mobil/`. GDScript books, transports
and draws (`MobilDesk`, `MobilNet`, `MobilView`). NivOS has three apps for it: E-Auto, Laden and
Navi (installed for new players, free in the store for everyone else).

## The car

Every player owns one electric car, `fahrzeuge` entry with `typ: "eauto"` and id `eauto`. It is
added to every life that has none, so old saves get it too. It is the car the player drives: the
game still lets you take any car on the road, and whichever you drive counts as yours (as before,
the car you leave stays parked and the previous one disappears).

| Field | Meaning |
|---|---|
| `wh` | energy left in Wh (new: full) |
| `akku_max` | 40 000 Wh |
| `akku` | percent, follows `wh` |
| `x`, `z`, `abgestellt` | where it was left; `abgestellt` false while it is driven |
| `reichweite_m` | range in m, only in the view sent to the player |

- **Driving** uses 2 Wh per metre, so a full battery lasts 20 km. The server counts the metres of
  accepted car movements (mode `AUTO`) and books them every 200 m and when the player gets out.
  One booking counts at most 5 km.
- **Getting out** parks the car at the last car position.
- **Empty battery**: the car still crawls at 4 m/s (14 km/h) so it can reach a station
  (`CarPhysics.RESERVE_SPEED`).

## Charging stations

The stations are chosen from the road network, so server and game always find the same ones: one
per 1.5 km of road, at least 4 and at most 16, spread out farthest-point first from the middle of
the city, at the right-hand roadside of an edge's middle (edges of at least 40 m, no highways or
ramps). Ids `s1`, `s2`, … and names like „Ladepunkt Volt“.

- `laden_starten {saeule}`: the car must be parked within 15 m of the station and not be full.
  Charging power is 33 Wh/s (about 120 kW): empty to full in about 20 minutes. Price 0.6 CR per kWh,
  rounded up; a full charge costs 24 CR.
- The server takes the price of what the cash can buy (at most a full battery) **in advance**
  (`geld_geaendert` with `grund: "laden"`). `leben.ladung` `{saeule, start, wh_start, wh_ziel,
  bezahlt}` runs on the server like a shift, whether game or app are open.
- When `wh_ziel` is reached, on `laden_beenden` and when the car drives off, the charge is settled:
  the battery gets what was charged and the unused rest of the advance comes back
  (`grund: "laden_rest"`).

## Navigation

### Every map, built automatically

Nothing in the navigation is tied to the built-in city. When a map loads (game, listen server
or dedicated server), `MobilNet.of` builds everything from that map's `StreetGraph` and city
plan: the road network for routing (car classes as `StreetGraph.CAR_CLASSES`), crossings and
turn steps, the charging stations beside the roads, the city plan for NivOS and the HUD
minimap, and the buildings of the 3D map. The map (`stadtplan` for NivOS, the HUD minimap) shows every
street and path of the plan, residential streets, lanes and foot, gravel and forest paths too,
so it works for orientation without a route and also on maps with no car roads; routes only
use the car roads. The minimap is always on. Building heights come from the table `hoehen.json`
for the built-in models; models a map brings on its own are measured when the map loads
(`ModelHeights`), so a new map needs no tool run. A map without car roads still has the map but no
routes ("Dorthin führt keine Straße").


- `navi_ziel {x, z, name?}` computes the shortest route on the car roads from the player's position
  (Dijkstra, every road both ways; start and goal at most 400 m from a road). `navi_ziel
  {loeschen: 1}` clears it. The route is not saved.
- The route is the fastest, not the shortest: A* over travel time with a speed per road class
  (highway 100, main road and ramp 60, boulevard 50, collector 40, grid 30 km/h) and 4 s for
  every turn, searched per arriving edge so the turn cost knows the direction (`route.rs`).
  `sekunden` is the estimated driving time. `schritte` are turn-by-turn steps
  `{art, x, z, bei_m}` with `art` one of `links`, `rechts`, `leicht_links`, `leicht_rechts`,
  `scharf_links`, `scharf_rechts`, `wenden`, `ziel`; `bei_m` is metres from the route start.
  Slight bends are only announced at crossings. `MobilNet.next_step` gives the next one for a
  position with `in_m`, the metres to it; the HUD minimap shows it.
- Game and NivOS Navi always show the same route: the server keeps it per player and every
  change (new goal, new route after leaving it, arrival, clear) goes as `navi_route` to the
  game and every app of the account. The full state (`zustand` on welcome and when an app
  connects) carries the running route as `navi` ({} without one), so a later or reconnected
  game or app picks it up. It is left out of the save.
- The server sends `navi_route {navi: {ziel, punkte, meter, sekunden, schritte}}` to the game and every app of the
  account. The game draws it as a pink band on the road and shows the distance in the status line.
- While moving, the server checks the position once a second: more than 35 m off the route gives a
  new route (at most every 3 s), less than 25 m before the goal ends it with `navi: {ziel,
  angekommen: 1}`.
- `stadtplan_holen` answers `stadtplan {plan: {strassen: [{k, p}], grenzen, saeulen, tarif,
  gebaeude_teile}}` (roads simplified to 2 m, whole metres); `gebaeude_holen {teil}` answers
  `gebaeude {teil: {teil, teile, gebaeude: [{h, p}]}}` with 500 building outlines and heights per
  part (Neontal: 2870 buildings, 6 parts); `ort_holen` answers `ort {ort: {x, z, yaw, modus}}`. All
  three only to the asking app.
- Building heights come from the models: `tools/dev/karten/modell_hoehen.gd` measures every
  building GLB and writes `native/rust/src/mobil/hoehen.json` (run it after new models; unknown
  models count as 10 m). The server plans the buildings once at start (`CityPlan`, cached).

## Taxis

Taxi stands come from the road network like the stations (`mobil/taxi.rs`): one per 1.8 km of
road, at least 3 and at most 12, on edges of at least 70 m, farthest-point first and away from the
charging stations. Each stand has a lit sign and three taxis waiting in a row at the right-hand
kerb; the game moves the row along the kerb until no street tree or lamp is in the way and leaves
out a slot that stays blocked. Ids `t1`, `t2`, … and names like „Taxistand Markt“. A map can mark
its own stands with the editor's „Halte“ tool (`haltepunkte` in the map format,
`mobil/taxi_marken.rs`); then only those count, each on the marked kerb.

- On foot, **E** at a waiting taxi opens the taxi map. A click asks `taxi_angebot {x, z}`; the
  server answers `taxi_preis {angebot: {meter, preis, ziel}}`. A second click (or Enter) sends
  `taxi_fahrt {x, z, name?}`: the server books the fare (`geld_geaendert`, `grund: "taxi"`) and
  answers `taxi_los {fahrt: {punkte, meter, preis, ziel}}`. N takes the navigation goal.
- **X** (pad RB) at the kerb (up to 8 m beyond the roadway) hails a taxi: it drives up from a node
  about 160 m away, along the road so that it stops on the player's side, and waits 90 s.
- The ride: mode `TAXI` (3). The way stays on the roadway (`mobil/taxi_weg.rs`: the off-road
  start and goal of the route are dropped) on the outer right-hand lane of each road class; the
  taxi joins it from the kerb over 10 m and eases over to the kerb in the last 15 m. Rust
  (`TaxiRideNative`, `mobil/taxi_fahrt.rs`) sets the speed by bends, the goal and the cars ahead.
  V (pad L3) switches between the back seat and the view from behind; mouse or right stick turn
  the head (or the camera around the taxi); E or Esc gets out on the way (no refund). At the goal
  the player gets out on foot at the kerb and the taxi drives off.
- Other cars: the taxi brakes for AI cars, the player's (parked) car, guests' cars and waiting
  taxis; held up within 25 m of the goal for 1.5 s it stops where it is. The AI cars brake for the
  driving and the waiting taxis (`VehicleTraffic.local_obstacles`). In multiplayer the server's
  AI only knows the taxi passengers' positions, not the waiting taxis. A saved
  position in mode `TAXI` comes back on foot.
- Fare: base fare plus one CR per started 250 m (default 5 CR; 2 km cost 13 CR). The server admin
  sets base fare, metres per CR and whether taxis run at all (`taxi`, `taxi_grundpreis`,
  `taxi_meter_je_cr`).
- Refusals: not on foot, too far from a road, no road to the goal, a goal closer than 40 m, not
  enough cash.

## The 3D map (NivOS)

The Navi app draws the city itself in perspective: roads on the ground, buildings as lit prisms
with neon edges back to front, the route, stations and markers on top. One finger moves the map,
two fingers zoom, turn and (up/down) tilt; buttons for north, 2D/3D, „to me“ and zoom. Tapping
the map sets the goal where the ray meets the ground. Zoomed in, only buildings within 2.5 × the
camera distance are drawn (at most 2.5 km).

Stations and routes need the server's street network: dedicated servers and the game's own local
server have it; without it only `laden_beenden` works.

## Open

- The own car is not placed in the world after a restart: the parked position is stored, but the game
  spawns no car there yet. Phase 8 (calling the car) builds on it.
- Stations are glowing placeholder pillars until there is a Blender model.
- Route on one-way streets and turn restrictions: there are none in the network yet.
- Taxis do not stop at red lights yet, and the taxi map has no gamepad control apart from N.
