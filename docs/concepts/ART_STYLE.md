# Art style: "Neon Pixel Noir"

## Ground rules

1. **Everything is made of cubes.** 1 voxel = 0.1 m for characters and props, 0.5 m for buildings.
   No rounding, no smooth normals.
2. **Always night.** Dark, desaturated surfaces (violet, blue and anthracite) with a few very bright
   neon accents. Light comes from windows, street lamps, signs and headlights.
3. **Pixel grid.** The world renders at a low resolution (360 px height by default, 180–720 in the
   settings) and is scaled up sharply. The UI stays crisp. Small textures (windows: 2 px per meter),
   `nearest` filter.
4. **Glow only on what glows.** Surfaces never glow. Whatever glows does so strongly (HDR energy
   2–5) with a clear hue from `NeonPalette`.
5. **Violet fog** swallows the distance. The skyline fades into purple.

## Color palette

Source of truth: `src/core/neon_palette.gd`.

| Role | Color |
|---|---|
| Sky | `#07040f` |
| Fog | `#120826` |
| Asphalt / sidewalk / curb | `#15131d` / `#2a2536` / `#3a3448` |
| Neon | pink `#ff2fd0`, cyan `#22e7ff`, yellow `#ffe14a`, green `#7cff4f`, orange `#ff6a2a`, violet `#a05cff` |
| Street lamps | warm `#ffc070`, cool `#9fe6ff` |
| Traffic lights | red `#ff2a3a`, yellow `#ffb020`, green `#2aff8a` |

## City elements (checklist)

- Streets: up to 2 lanes per direction, double yellow center line, white edge lines, stop lines,
  zebra crossings at every junction
- Sidewalks: raised (curb 0.18 m), tile grid, street lamps about every 9 m
- Junctions: traffic light poles with arms over the lane, pedestrian signals at both ends of every
  crossing
- High-rises: setbacks, rooftop units (AC, water tank, antenna with a blinking red light), neon roof
  edges
- Neon signs: vertical (RAMEN, HOTEL, BAR …), horizontal above shop fronts, rooftop billboards; some
  flicker
- Life: people walking, some with a dog on a glowing leash, small groups in front of shops

## Characters: variety through data

`CitizenProfile` (Resource) combines traits **independently**:

| Trait | Values |
|---|---|
| `height_scale` | 0.78–1.15 |
| `build` | slim / medium / broad (torso width 0.9–1.2) |
| `presentation` | `FEMININE`, `MASCULINE`, `ANDROGYNOUS` (only shifts probabilities for hair and clothes, never behavior) |
| `skin_tone` | 6 tones from `NeonPalette.SKIN_TONES` |
| `hair_style` | short, long, bun, mohawk, bald, cap |
| `hair_color` | natural or neon |
| `outfit` | trousers / skirt / dress; top color; optional jacket |
| `accessory` | none, glowing phone, headphones, umbrella |
| `walk_speed` | 1.1–1.7 m/s |
| `has_dog` | about 25 % → `DogProfile` (size 0.6–1.1, fur color, ears up/floppy) |

No stereotypes: every combination is allowed, and clothing is never tied to `presentation`, it only
becomes more likely.
