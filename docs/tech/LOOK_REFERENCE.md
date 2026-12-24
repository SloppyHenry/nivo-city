# Look reference: dimensions and rendering values

The look of the game was first prototyped in a small Three.js mockup. Its values are the reference
for lighting, streets, buildings and signs; where Godot needs different numbers, the reason is
noted. Units are meters and seconds. `tools/dev/messung/lum_report.py` compares screenshots against
the reference images in `docs/reference/`.

## Night look of the city today

The city no longer follows the mockup in brightness: neon carries the street, everything else
steps back. The numbers live in the code; this is how they belong together.

- **Order of brightness:** neon (tubes, signs, own neon of the house models) > lamp glass >
  windows > moon and ambient light. A light source stays below about 1.4, otherwise Godot's glow
  turns it into a white ball that hides what is behind it.
- **Neon on houses** (`CityNeon`): the Rust module `neon` finds roof edges, wall edges and free wall
  on every house model and decides by place which house gets what. Amounts per building group and
  quarter are in `resources/config/city_neon.json` (`factor` scales a quarter), pictures in
  `city_neon_signs.json`. Nothing is part of the house models.
- **Signs shine** through `LightBudget` like the lamps: short range and fast falloff, a halo around
  the sign instead of a colored wall. Their light on the ground is an additive plane.
- **Lamps** give little real light with a slow falloff; the spot on the ground has no rim.
- **Headlights** are weak on purpose, they must not bleach facades, snow or people.
- **Streets** are always glossy (`WeatherView.MIN_WET`), they mirror the neon in dry weather too.
- **Slow swelling** of some signs takes seconds and stops with the option `reduce_flashing`.
- `tools/dev/bilder/licht_orte.gd` takes pictures at fixed places for before/after comparisons.

## Rendering and camera

- Camera: FOV 48, near 0.5, far 400, orbit target (0, 3, 0), max. polar angle 0.47·π, distance
  6–130.
- Fog: exponential, density = setting × 0.021 (default 0.4 → 0.0084); color `NeonPalette.FOG`.
- Bloom in the mockup: strength 0.8, radius 0.35, threshold 0.72; ACES tonemapping, exposure 0.9.
- Godot's glow has no radius. `NightEnvironment` spreads it over glow levels 1–6 (`GLOW_LEVELS`
  `1.0, 0.7, 0.45, 0.3, 0.2`) and sets `GLOW_BLOOM` to 0.35. Threshold 0.55 instead of 0.72 and
  strength 1.0 instead of 0.8, because Godot's glow is weaker per pixel. `GLOW_BLEND_MODE` is
  additive like the mockup's bloom pass.
- Godot applies glow before tonemapping, the mockup applied bloom afterwards. ACES pushes the halos
  below 1.0, so bright cores (lamp heads, neon edges, sign borders, markings) are brighter than in
  the mockup to compensate.
- Sky `#07040f`; moon (icosahedron r = 6) at (−120, 95, −160) in `MOON` × 1.4, without fog.
- Godot has no hemisphere light: `NightEnvironment` mixes the sky part `AMBIENT_SKY` × 0.55 and the
  fill color `AMBIENT` × 0.35 into one ambient color (energy 1). The ground is therefore slightly
  darker than in the mockup.
- Stars: 500 points on radius 260, elevation 0.08–1.2 rad.

## Streets

- Half roadway width R = 4 (2 lanes of 4 m), sidewalk S = 3, curb 0.18 high (edge 0.20 × 0.18).
- Crossing center C = R + 1.5 = 5.5 from the junction center; stop line STOP = R + 3 = 7.
- Double yellow center line: 2 × 0.1 wide, offset ±0.13; white edge lines 0.12 wide at ±3.65.
- Zebra stripes 0.5 × 2.4, step 1.0, from −3.5 to 3.6 across the roadway.
- Stop line only on the incoming lane: 3.7 × 0.35.
- Markings are unlit surfaces (white × 0.75, yellow × 0.8 via `NeonPalette.flat()`; zebra stripes
  × 0.55).
- Sidewalk tiles about 1.5 m with 1 px joints.

## Buildings

- Footprint near 5–9 m, far 7–13 m, gap 0.8–1.6 m; detail range up to 46 m, skyline up to 84 m
  (75 % occupied there).
- Height near 6–18 m (+30 %: +10–30 m, plus up to 8 m towards the center), far 10–45 m.
- Setback for h > 14 with 55 %: footprint × 0.55–0.8, height 4 … 0.6·h.
- Windows: texture 2 px per meter, a window on every other pixel, luminance 0.18–0.5, 8 % fully
  lit, colors `WINDOW_WARM/COOL/MAGENTA`, brightness 0.35–1, emission 1.25. The facade shader dims
  the emission to 0.35 between 70 m and 260 m, like the mockup's fog.
- Rooftop units (near): up to 3 boxes 0.8–1.6 × 0.5–1 × 0.8–1.6 (60 % each), 30 % water tank
  r 0.8, h 1.4.
- Antenna for h > 22 with 70 %: mast 0.12 × 4; red blinking light 0.3³, cycle 1.6 s, 0.25 s on.
- Neon roof edge 40 %, `NEON_ENERGY` 3.6 (mockup 2.2; Godot's tonemapping pushes values below 1.0).

## Street lamps

- Every 9 m from 13 m off the junction center up to 76 m, both sides at ±4.35.
- Pole 5 m, lamp at 4.9; color alternating `LAMP_WARM`/`LAMP_COOL`.
- Real light: range 13, only the nearest ones (`LightBudget`); the rest use emission and an
  additive ground cone r = 3.
- `LightBudget.LIGHT_ENERGY` is 14, which matches the mockup's look on the asphalt. Lamp head 4.6,
  ground cone opacity 0.5 (falloff 1 in the center, 0.35 at half radius).

## Neon signs

- Vertical (65 % per facade, only h > 8): RAMEN, HOTEL, BAR, SUSHI, TAXI, CLUB, NEON, PIXEL, DISCO,
  KEBAB, BYTE, NUDEL; height = letters × 0.9 + 0.3, 0.18 thick, 1.15 deep, 0.7 in front of the
  facade, at 5 … 12 m.
- Horizontal above shops: 24/7, ARCADE, KARAOKE, CAFE, VOXEL BAR, NOODLES, KIOSK, TATTOO, PIZZA,
  LIVE; at 3.3 m, width min(0.7·facade, letters × 0.55 + 0.6), 0.85 high; light strip at 2.6 m.
- Rooftop billboards (h > 18, 20 %): PIXEL, VOXEL, NEON, BYTE; 2.6 high.
- Font: 8 px Press Start 2P, face white × 2.6, border neon color × 1.6.
- Flicker (25 % of signs): fast on/off in the last 0.4 s of a 5.3 s cycle, off = 0.25.

## Traffic lights

- Vehicle signal per approach: pole 5.6 high at right·(R + 0.45) and −(STOP + 1) before the
  junction; arm 2.6 long at 5.5 m; head 0.5 × 1.35 × 0.5, lamps 0.3³.
- Phases: NS_GREEN 12 → NS_YELLOW 2.5 → ALL_RED 2 → EW_GREEN 12 → EW_YELLOW 2.5 → ALL_RED 2
  (cycle 31.5 s).
- Pedestrians cross the NS street while EW is green (and vice versa); green 12 s, blinking at 3 Hz
  in the last 4 s.
- Pedestrian signal: pole 2.3, head 0.36 × 0.7 × 0.36, lamps 0.26.
- Lamp on: color × 3.2, off: color × 0.07. A phase change only writes the lamps of that junction
  (`TrafficLayout.lamp_groups`) and skips unchanged values.

## Visibility

`VisibilityFade` fades out meshes far from the camera: people and dogs from 120 m to 180 m, cars
from 240 m to 320 m. At that distance they are only a few pixels tall, but it cuts the draw calls of
the wide overview by about three quarters.

## Pedestrians

- 1.1–1.7 m/s, size × 0.78–1.15, build × 0.88–1.22.
- Skin `SKIN_TONES`; clothes #2b2d42, #8d1e5a, #1e6f8d, #3a3a3a, #6b2fa0, #1f7a4a, #a0522d,
  #d0d0d8, #1a1a2a, #b03a2e; natural hair, 20 % neon.

The reference images describe the original small grid city. The large map with districts has
deliberately changed the look, so brightness and glow no longer match the old target ranges
exactly.
