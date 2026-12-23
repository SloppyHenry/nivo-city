# Architecture

## 1. Guiding principles

1. **Feature folders, not type folders.** Scene (`.tscn`) and script (`.gd`) live side by side in
   the folder of their feature.
2. **Composition over inheritance.** Small component nodes with exactly one job, no god objects.
3. **Signals up, calls down.** A node only calls methods on its **children**. Upwards and sideways
   it communicates through **signals**. System-wide events go through the `EventBus`.
4. **Data in resources.** Configuration and variants (citizen profiles, building styles, traffic
   light timings) are `Resource` classes with `@export` fields (`.tres` files in `res://resources/`),
   not scattered through the code.
5. **Procedural and deterministic.** The city is generated from a seed. Same seed, same city.
   Randomness only comes from a `RandomNumberGenerator` instance that is passed in, never from the
   global `randf()`.
6. **Logic separate from presentation.** Rules (traffic light phases, pathfinding, "may I cross?")
   are plain classes (`RefCounted`) without node dependencies, which makes them testable. Nodes only
   display and forward.

## 2. Folder structure

```
res://
├── project.godot
├── src/
│   ├── autoload/          # ONLY the 3 allowed singletons (see 3.)
│   ├── avatar/            # Player figure: Avatar, AvatarMotion (clips), LookModifier, MonitorFace
│   │   ├── build/         # AvatarColors (figures themselves: v2/ — V2Rig, V2Mapping, V2Materials)
│   │   └── data/          # AvatarConfig, AvatarCatalog, AvatarGenerator, AvatarCheck, AvatarProfile, AvatarStore
│   ├── core/              # Cross-cutting: palette, state machine, settings, audio, helpers
│   ├── game/              # Game session: pause, saves, NetSession, MapMatch
│   │   ├── net/           # GameMessage, GameLink, LocalLink, NetLink, NetServer, IrohGameLink, ServerAddress, PlayerName
│   │   ├── server/        # ServerCore, ServerHub, JoinRules, PlayerToken, WorldStore (pure logic); GameHost, DedicatedServer (nodes)
│   │   ├── client/        # GameClient, ClientState, ServerTime, TokenStore, RemotePlayers
│   │   └── accounts/      # Accounts on servers with an admin service
│   ├── ui/                # main menu, settings, avatar editor, HUD, dialogs, theme, reusable components
│   ├── world/
│   │   ├── world.tscn     # Root of the game world
│   │   ├── assets/        # GLB pipeline: GlbMeta, GlbFlattener, AssetTheme, PlantMotion
│   │   ├── environment/   # PixelViewport, NightEnvironment (sky, fog, glow), scanlines
│   │   ├── streets/       # Street plan, graph, meshes, editor overrides; rules/ (see docs/tech/STREET_RULES.md)
│   │   ├── city/          # CityConfig, CityBuildings, block, island and park planners
│   │   ├── maps/          # Map format (docs/tech/MAP_FORMAT.md)
│   │   ├── terrain/       # Height field, terrain mesh
│   │   ├── interiors/     # Enterable buildings (docs/concepts/INTERIORS.md)
│   │   ├── life/          # CityLife: lamps, traffic lights, furniture, signs, traffic, pedestrians
│   │   ├── traffic/       # Traffic lights, crosswalks, lane network (lanes/)
│   │   └── …              # voxel, roads, props, greenery, citizens, dogs, vehicles
│   ├── build/             # Build mode: camera, plan, dock, history; roads/, houses/, terrain/, maps/
│   ├── actors/            # citizens, dogs, vehicles
│   └── player/            # Drivable car, figure on foot, switching between bird's eye, foot and car
├── resources/             # config/, city/, karten/ (maps), staedte/ (cities), interiors/, world/
├── assets/                # fonts, audio, shaders, textures, models/ (own GLBs via Git LFS)
├── native/                # Rust GDExtension (native/README.md)
├── tests/                 # test_runner.gd, unit/test_*.gd, helpers/
├── tools/                 # check.sh, native_build.sh; server/ (export, container runs), release/, dev/
├── deploy/                # Dockerfile of the dedicated game server
├── installer/             # Installer templates for Linux and Windows
└── docs/
```

## 3. Autoloads (singletons): exactly three

| Name | File | Job | Not allowed |
|---|---|---|---|
| `EventBus` | `src/autoload/event_bus.gd` | Only `signal` declarations for system-wide events | No logic, no variables |
| `Settings` | `src/autoload/settings.gd` | Load and save settings (`user://settings.cfg`), apply display and audio (via `DisplayApplier`/`AudioApplier`); signal `changed(section)`. Catalogue: `docs/tech/SETTINGS.md` | No UI code, no access to the world |
| `SceneRouter` | `src/autoload/scene_router.gd` | Scene changes with fades (`go_to(scene_path)`), central path constants, global overlay (fade, FPS) | No game logic |

## 4. Scene flow

```
main_menu.tscn ──Start──► NewGameFlow (editor → map) ──► build_world.tscn (play)
     │  ▲                              │
     │  └───────────Esc / back─────────┘
     ├──Settings──► settings_menu.tscn (as an overlay instance, no scene change)
     └──Quit──────► get_tree().quit()
```

### Server and client

Client and server only talk through messages (`GameLink`). Three ways to start, same code:

| Mode | Server | Player in the process | Guests |
|---|---|---|---|
| Single player | `GameHost` in the world | `LocalLink` | – |
| Listen server (Multiplayer → Host) | `GameHost` in the world, listens once it is ready | `LocalLink` | `NetLink`, `IrohGameLink` |
| Dedicated (`-- --server`) | `dedicated_server.tscn`, no rendered world | – | `NetLink` |

In multiplayer only the server saves (`user://server/<world>/welt.sqlite`, SQLite via Rust `WorldStoreNative`: one row per player and per top-level part, only changed rows are written; an old `welt.json` is migrated once and kept as `welt.json.alt`).

### Avatar profile

`AvatarConfig.to_dict()` is sent to the server as a request with `hallo` or `avatar_aendern`. The
server checks it (`AvatarCheck`: known parts, color indices, size), stores it in the player record,
sends the player the new state and everyone else a `profil` message. Figures (own and others) only
show what the server confirmed. Parts live in `assets/models/menschen/`
(`docs/tech/AVATAR_ASSETS.md`) and are loaded on demand.

Sign-in without a password: when a name joins for the first time, the server hands out a token
(`willkommen.token`), stores only its hash and requires it in `hallo.token` from then on. The client
keeps it in `user://server_tokens.json`. Servers with an admin service can use accounts instead.

## 5. World systems: responsibilities

| System | Class(es) | Knows | Does NOT know |
|---|---|---|---|
| Street plan | `StreetPlanData`, `StreetGraph`, `BlockFinder` (pure) | Map data | Nodes, rendering |
| City generation | `StreetBuilder`, `CityBuildings`, `CityLife` | StreetGraph, GLB planners | Pedestrians, cars directly |
| Street network | `StreetGraph`, `StreetSpans`, `LaneNet` (lanes, turn paths), `GraphSidewalks`/`SidewalkGraph` | Geometry, nodes/edges | Traffic light states |
| Traffic lights | `TrafficPhaseModel` (pure, testable), `TrafficLightController` (node), `TrafficLight`, `PedestrianSignal` | Phases, timings | Who is waiting |
| Crosswalks | `Crosswalk` | Own area, who is on it | Traffic light logic |
| Pedestrians | `Citizen` (Node3D), `CitizenProfile` (Resource), `CitizenBody` (voxel mesh), `CitizenBrain` (state machine) | SidewalkGraph, asks traffic lights/crosswalks through an interface | Cars directly |
| Dogs | `Dog`, `DogProfile`, `Leash` | Their owner (target node) | Traffic |
| Vehicles | `Vehicle`, `VehicleAI`, `PlayerCar` | Lanes, traffic lights, crosswalk occupancy | Pedestrian internals |
| **Buildings with bays** | `native/rust/src/sim/station_bays.json` lists per building model the bays (place, direction, floor, gate, vehicle). `stations.rs` finds the way from each bay to the street for any map, `station_runs.rs` lets the vehicles stand, leave through the gate on a call, return and back in (server-led). `StationCars` and `StationGates` only show it. Endurance run: `tools/dev/messung/station_soak.gd`. |

**Traffic rule interface** (prevents circular dependencies): pedestrians and cars only ask
`TrafficLightController.can_pedestrian_start(crossing_id, needed_seconds) -> bool`,
`TrafficLightController.get_vehicle_signal(approach_id) -> Signal` and
`Crosswalk.is_occupied() -> bool`. Nothing else.

## 6. Rendering pipeline (pixel look)

```
Window (e.g. 1920×1080)
├── UI  ── base 640×360, stretch canvas_items + expand, integer scaling → always crisp
└── PixelViewport (Control, full rect)
    ├── TextureRect (filter NEAREST) ← shows the SubViewport texture, scaled up sharply
    └── SubViewport, size = render_height × window aspect ratio (default 640×360)
        └── 3D world (NightEnvironment, camera, city …)
```

- The **pixel size** (`graphics.render_height`: 180/270/360/540/720) only changes the SubViewport,
  not the UI. The world stays evenly pixelated at any window size and aspect ratio.
- `project.godot`: UI base 640×360, stretch `canvas_items`, aspect `expand`, scaling `integer`,
  texture filter `nearest`.
- Renderer **Forward+** (many lights, glow, SSAO, SSR, volumetric fog).
- `NightEnvironment` (WorldEnvironment): background `NeonPalette.NIGHT_SKY`, glow on, subtle depth
  fog in `NeonPalette.FOG`, ACES tonemapping, brightness/contrast/saturation adjustments. All values
  come from `Settings.data.graphics`/`display` (`docs/tech/SETTINGS.md`).
- Glowing surfaces: `StandardMaterial3D` with `emission_enabled = true`,
  `emission_energy_multiplier` 2–5. No real light per window.
- Real `OmniLight3D` only for street lamps near the camera. `LightBudget` only turns on the N
  closest, N from `graphics.light_quality` (8/16/24/40). The rest glow through emission only.
- Repeated objects (lamps, window grids, markings) use `MultiMeshInstance3D`.

## 7. Performance budgets (target: Apple Silicon / mid-range PC)

| What | Budget |
|---|---|
| FPS in menu and world | ≥ 60 |
| Draw calls in the world | < 2000 |
| Active pedestrians | `CityConfig.max_citizens` × `graphics.citizen_density` |
| Real lights | 8 / 16 / 24 / 40 depending on `light_quality` |
| City generation time | < 2 s |
