# Phase A3 report: Blender cars in the game

Source: `neonpixel-fahrzeuge` (Blender package, `export/einzeln/*.glb`), synced with
`tools/dev/sync_assets.py` into `assets/models/fahrzeuge/` (8 GLBs: 7 AI types + `getunt`).

## A3.1 AI cars by type

- `VehicleModels` (`src/world/vehicles/vehicle_models.gd`) loads each type once and flattens it into
  a near mesh (body, doors, windows, tailgate; no wheels, no interior, no indicators/brake light)
  and the GLB's own far mesh (`_fern`, from `fern_ab_m` = 45–65 m). Each has at most two surfaces:
  plain (vertex colours, shared shader `vehicle_body.gdshader`) and glow (emission).
- Paint: the `lack` role from `lichtrollen` is marked in the vertex colour and takes the per-car
  instance shader parameter `lack_farbe` (palette as before, `VehicleParts.paint_of`).
- Wheels: `VehicleWheels` draws them as one MultiMesh per type (one buffer upload per frame),
  rolling by the distance driven; only cars nearer than the far-LOD distance get them.
- Lights: `VehicleLights` takes each car's half length for cone/tail spot and the mean of
  `scheinwerfer_m` for the real headlights.
- Type choice: `VehicleModels.ai_type_for(n)` – deterministic by spawn number (same on guests).

Lengths (gap / lane logic unchanged, as required; it still assumes 4 m):

| Type | laenge_m | breite_m | hoehe_m | radstand_m |
|---|---|---|---|---|
| kleinwagen | 3.55 | 1.60 | 1.80 | 2.30 |
| limousine | 4.75 | 1.80 | 1.80 | 3.10 |
| kombi | 4.75 | 1.80 | 1.80 | 3.10 |
| suv | 4.70 | 2.00 | 1.95 | 3.00 |
| pickup | 5.35 | 2.00 | 2.05 | 3.60 |
| transporter | 5.15 | 2.00 | 2.60 | 3.50 |
| bully | 4.55 | 2.00 | 2.30 | 2.90 |
| getunt (player) | 4.55 | 2.00 | 1.35 | 2.90 |

Draw calls per car: old voxel car 3 surfaces; now near 2, far 1 (bully 2), plus one wheel batch
per type for all cars (≤ 7). Near triangles 3.0k–4.6k per car.

## A3.2 Player car

`PlayerCarModel` (`src/player/player_car_model.gd`) instantiates `getunt.glb` (turned to +z),
paints `lack`, hides the far mesh, caps the GLB's underglow light (Blender watts were blinding).
Wheels roll, front wheels steer, steering wheel (±450°) and speedometer needle follow, brake light
while braking (key or throttle against travel), indicator on the steering side blinks (0.7 s).
`getunt` has no `bremslicht` part → a fallback emissive bar at the rear (fix in Blender later).
Phone holder: each model has `handy_anker` (next to the steering wheel at the vent); `PlayerCar`
sets it as meta and `PhoneProp.mount` uses it (fallback `VehicleParts.PHONE_MOUNT`).

## A3.3 Measurement (160 citizens, 60 cars, `perf_driver.gd -- raw pop:160:60`, 1280×720)

| Build | fps | draw calls |
|---|---|---|
| before (3ba64cc) | 60.0 / 60.0 | 802 / 734 |
| after, first version | 52.2 / 54.6 | 808 / 747 |
| after, wheel buffer upload | 59.3 / 56.7 / 56.7 | 887 / 800 / 744 |

≥ 55 fps reached. The wheel update was the cost (≈ 1 ms); `off:wheels` was added to `perf_driver`.

## A3.4 Note: buses, lorries, two-wheelers (phase 12 "Fahrzeugtypen")

`bus`, `muellwagen`, `lkw` (and the special vehicles: taxi, police, ambulance …) exist as GLBs and
would load through `VehicleModels` unchanged (wheels already support more than four, `rad_h2l`).
What `VehicleDriver` / the Rust lane logic would need:
- per-vehicle **length** in gap and spawn spacing (`car_gaps`, `_fits`, Rust gaps) instead of 4 m;
  even today's cars range 3.55–5.35 m, so bumpers of long types can overlap slightly;
- **turning**: wheelbase-based minimum radius / wider turning lanes at junctions, buses must not
  cut corners; possibly lane restrictions (bus lanes, no lorries in the old town);
- speed and acceleration profiles per type; bus stops (halt at `bushaltestelle`);
- two-wheelers: narrower width so two can share a lane, lean instead of steer visuals.
**STOP** here as specified; nothing of this is implemented.

## Images

`docs/screenshots/a3_autos/`: `blender_auto_<typ>.png` (one per AI type),
`spielerauto_bremsen.png` (brake light), `spielerauto_lenken.png` (steered front wheels).
Scripts: `tools/dev/bilder/blender_autos_shot.gd`, `tools/dev/bilder/spielerauto_shot.gd`.

## Open points

- `tools/dev/messung/drive_driver.gd` already fails before this change (Nil → int in `_spawn`).
- Remote players (`remote_player.gd`) still show the voxel car.
- AI front wheels do not steer; doors/radio interaction come with phases 16/19.
