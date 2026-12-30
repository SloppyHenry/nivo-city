# Traffic and pedestrians in multiplayer: the server simulates

Goal: cars and pedestrians look the same on every client. The server simulates them, the clients
only display them. Single player is unchanged.

## 1. Why a shared seed is not enough

Traffic lights already follow the server clock (`share_light_clock`). Cars (`VehicleTraffic`, up to
150) and pedestrians (`CitizenSpawner`, up to 400) start with fixed seeds, so IDs, colors, profiles
and start positions match. After that, independent clients drift apart within seconds:

1. The step size depends on the frame time (`_process(delta)`).
2. The level of detail depends on the local camera (`ActivityLevel`): distant figures only update
   every 4th frame, sleeping pedestrians not at all, and what is on screen does not change lanes
   (`watched`).
3. Only the local player's car counts as an obstacle (`VehicleTraffic.obstacle`).
4. Players join later; the simulation starts when loading.

## 2. Options

### A. Server snapshots around each guest (send state, client interpolates)
The server simulates everything. Five times per second it sends each guest the positions of all
cars and people nearby, packed in binary. Distant cars are sent once per second because they are
visible from the bird's eye view up to 2 km (`VisibilityFade.CAR_END`). The client interpolates
between the last two states.
- Pro: exactly the same result, errors heal by themselves, simple code, works with any AI logic.
- Con: needs constant bandwidth, and the display lags about 0.2 s behind the server.

### B. Deterministic lockstep with corrections
Server and clients run the same simulation at a fixed rate (e.g. 20 Hz) with the same seed. The
server only sends events (player cars as obstacles), a checksum and occasional corrections.
- Pro: almost no bandwidth (below 0.5 kB/s).
- Con: a big rewrite. Levels of detail go away, so every client simulates all 550 figures in full.
  GDScript floating point results must be identical on all platforms (sin/cos on ARM and x86, Rust
  `JunctionGate`). Joining needs the full state, and every divergence needs a correction protocol.
  Hard to debug.

### C. Path events (dead reckoning on lanes and sidewalks)
The server only sends changes: new lane, new speed, stop. The client follows the lane itself.
- Pro: about 0.5–1 kB/s.
- Con: the client needs the full lane and sidewalk graphs with identical geometry. Following
  distance, lane changes, groups and dogs all have to become events, which means a lot of protocol.
  Errors go unnoticed.

### Chosen: A
A is by far the easiest to get right, and the bandwidth fits (section 4). B and C save bytes but
cost weeks and carry risk. A can be made leaner step by step (deltas, only changed figures) without
changing the principle.

## 3. Design

### Server
- **Source:** on a listen server it is the host's own `CityLife`; the host simulates anyway, and
  its view is the truth. The dedicated server builds a headless `CityLife` from the map
  (`ServerCity`: streets, buildings as data only and city life, without meshes; the server
  package lacks most models and plans the same city from `resources/world/building_meta.json`).
  Its streets lie on the terrain of the map like the players' (`ServerStreets`): same profiles,
  same surface, so a car has the same height on both sides, also on bridges and in tunnels.
- **`TrafficFeed`** (`src/game/server/traffic_feed.gd`) runs from `GameHost._process` after
  `ServerHub.tick`:
  - For every guest who is outside (`ort` empty) and has a position, it sends the cars within
    200 m and the people within 180 m every 0.2 s, plus all cars every 1.0 s.
  - It registers guest positions as extra activity centers with `VehicleTraffic`/`CitizenSpawner`,
    so figures near a guest keep full detail even when the host camera is far away.
  - Guests in a car count as obstacles (`extra_obstacles`), so the AI brakes for them too.
- On the dedicated server, without a camera, everything near a guest runs at full detail (60 Hz
  server loop). Far from all guests, cars only update roughly and people sleep (`headless`). The
  car gap search runs in Rust (`CarGapsNative`, with a GDScript fallback). Measured without guests:
  about half a CPU core and about 290 MB RAM.

### Message `verkehr`
```
{"typ":"verkehr","spieler_id":"…","daten":"<base64>"}
```
`daten` is packed in binary by `TrafficCodec` (little endian):

| Part | Bytes |
|---|---|
| Version (3) | 1 |
| Number of cars | 2 |
| per car: id u16, x i16, z i16 (10 cm), y i16 (2 cm), heading u8, signals u8 | 10 |
| Number of people | 2 |
| per person: id u16, x i16, z i16 (10 cm), heading u8, flags u8, reaction u8 | 9 |

Car signals: 1 horn, 2 hazard lights, 4 blue light and siren, 8 police, 16 ambulance.
Person flags: 1 walking, 2 crossing, 4 greeting, 8 stumbling, 16 dog barks, bits 5-7 the pose
(32 inside, 64 seated, 96 bent; with 128: talking, eating, knocked out, looking). Reaction: low
five bits the code (`CitizenReact`), top three bits the head turn in eighths of a turn.

Optional sections follow, which an older guest ignores: loose dogs, cars players have taken, and
on maps with terrain the street height under each person (count u16, i16 each on the 2 cm grid,
in the order of the people). Flat maps send a count of 0 there.

Players' cars: a game puts them on its own topmost street. Below a bridge and in a car park the
server adds `hoehe` to the `mitspieler` entry and to `geparkt` (`RoadLevels`, taken from its own
street surface), so that nobody sees such a car on the bridge.

Ground positions use a 10 cm grid and reach ±3276 m, which covers maps of 3 km off centre
(Neontal reaches past 1 km). Heights keep a 2 cm grid. Version 1 used 2 cm for x and z and cut
everything beyond ±655 m. Version 2 had no signal and reaction bytes; a guest still reads it
(both then count as 0) and drops packets of any other version.

### Client (guest)
- `GameClient` emits `traffic_received(daten)`.
- `TrafficMirror` (`src/world/life/traffic_mirror.gd`) only switches on **with the first
  `verkehr`**. A server without a traffic source leaves the local simulation running as before.
- Once active, it puts `VehicleTraffic`/`CitizenSpawner` into `mirrored` mode: spawning continues,
  simulation stops. It matches figures by ID (same seed, so same IDs, colors and profiles) and
  interpolates each one from the shown to the new state over the time since the last update
  (0.1–1.5 s). Figures without updates fade out: people after 1 s, cars after 3 s.
- Walk animation, stepping onto curbs and the dog run locally via `Citizen.mirror()`.

### Cars players take over
A player can get into any car of the traffic. It then has to leave the server's traffic, or the
others would see it drive on beside the player's one.
- `auto_einsteigen` carries the car's number (`nummer`) if the server says `wagen_nummer: 1`.
- The server (`TakenTraffic`, rules in Rust `traffic_taken.rs`) checks that the car is in its
  traffic and within 12 m of the player's position plus half its length (guests see it a little
  late), and removes it. Whoever asks second gets `fehler` with the code `auto_weg`; their game
  puts them out of the car again.
- `verkehr` ends with the numbers of all missing cars (count u16, u16 each, behind the dogs).
  Guests remove these cars, also those who join later. An older client ignores the section.
- The number stays with the player's record while they drive the car or have left it standing.
  20 s after nobody has it any more it comes back under the same number: on a lane at least 80 m
  from every player, or, if it belongs to a bay, into its bay once nobody stands there.
- Without a number the server refuses as well (`auto_weg`), unless the player gets back into the
  car they left standing (`wieder: 1`, within 20 m). A guest who joins sitting in a car starts in
  one of their own game: it goes when they get out, and the server's traffic keeps its car.
- A server without a traffic source (single player, listen server) takes every car as it is.

### Single player
Unchanged: without `listen` there is no `TrafficFeed`, without `verkehr` no mirror.

## 4. Bandwidth (estimate)

Density in Neontal: 150 cars and 400 people on about 0.8 km² of city.

| Part | Figures | Bytes | Rate | B/s |
|---|---|---|---|---|
| Cars nearby (≤ 200 m, ≈ 0.13 km²) | ≈ 25 | 250 | 5/s | 1125 |
| All cars (distant rate) | 150 | 1500 | 1/s | 1500 |
| People nearby (≤ 180 m) | ≈ 60 | 540 | 5/s | 2700 |
| Header, base64 (+33 %), JSON wrapper | | | | ≈ 1700 |
| **per guest** | | | | **≈ 6.5 kB/s** |

With 16 guests that is about 105 kB/s, i.e. **≈ 0.85 Mbit/s** extra upload for the host. Together
with player positions (`mitspieler`) it adds up to about 3–4 Mbit/s, which is too much for slow
DSL. Planned savings, in this order:
1. Only send figures that moved since the last update (about half wait at traffic lights): ≈ −30 %.
2. A binary channel instead of base64 in JSON: −25 %.
3. People only within 120 m (beyond about 100 m they are just pixels): ≈ −50 % on the largest part.

With 1 and 3 it would be about 3.5 kB/s per guest. These numbers are estimates;
`ServerHub.bytes_total()` measures the real value, and a unit test checks the packet size.

## 5. Open items

- The savings above and a load test with 16 bots.
- **Density:** the server should send its car and people count in `willkommen`, and guests spawn
  exactly that many regardless of their own graphics settings. Until then guests miss figures if
  their density is lower than the host's.
