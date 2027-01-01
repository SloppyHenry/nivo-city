class_name NeonPalette
extends RefCounted
## Central color palette of the city.
## Rule: NO color literals are used outside this file.
## Glowing colors (neon, lamps, windows) get an energy factor > 1 via [method hdr]
## so the WorldEnvironment glow picks them up.

# --- Environment ----------------------------------------------------------
const NIGHT_SKY := Color("07040f")
const FOG := Color("1a0b33")
const AMBIENT := Color("2a2150")
## Sky share of the ambient light as in the look reference (hemisphere light from above).
const AMBIENT_SKY := Color("4a3a90")
const MOON := Color("e8e2ff")
## The 3D city's night light: a muted mauve sky share and a dark plum fill, low enough that
## the neon colors the facades; the sky itself stays violet.
const CITY_AMBIENT := Color("322a38")
const CITY_AMBIENT_SKY := Color("504048")
const CITY_FOG := Color("2a1a12")
const FOG_LIT := Color("2a2520")  # option `fog` above its default
## Moonlight in the city: neutral cream instead of the cool UI color MOON.
const CITY_MOON := Color("f0ebe0")
## Warm look (WarmGrade): cream tint of the glow haze (nearly neutral, so pink
## neon stays pink instead of turning salmon red), and where the color curve
## maps mid gray (0.6) and white: midtones only a touch warmer (taking blue out
## of the mids turned violet walls reddish), highlights cream instead of white.
const CITY_GLOW_TINT := Color("ffeedd")
const CITY_GRADE_MID := Color("a09a92")
const CITY_GRADE_HIGH := Color("fff2db")
## Bright strip at the horizon; mountain ridges stand out against it as silhouettes.
const HORIZON_GLOW := Color("2e1a5c")
## Warm city glow at the horizon: beige light in violet haze, no red.
const CITY_SKYGLOW := Color("7a5236")

## Voxel clouds in the night sky: just above the sky color, rim in the horizon tone.
const CLOUD := Color("140a26")
const CLOUD_RIM := Color("2e1a5c")

# --- Ground & street ------------------------------------------------------
const ASPHALT := Color("15131d")
const SIDEWALK := Color("2a2536")
const CURB := Color("3a3448")
const SIDEWALK_JOINT := Color("5a4a86")
## Dark joints between the sidewalk slabs (wet look).
const SLAB_JOINT := Color("15121e")
const MARKING_WHITE := Color("bbbbcc")
const MARKING_YELLOW := Color("e0b830")

# --- Buildings -------------------------------------------------------------
const BUILDING_BASE: Array[Color] = [
	Color("1a1726"),
	Color("201a2e"),
	Color("16202a"),
	Color("241a24"),
]
const WINDOW_WARM := Color("ffd38a")
const WINDOW_COOL := Color("8fe8ff")
const WINDOW_MAGENTA := Color("ff8bf0")
const WINDOW_DARK := Color("0d0c16")
## Lit windows of the 3D city: homely golden tones only. The GLB panes come in
## cyan, pink, green and violet (glaslicht_*); under the warm grade pink turned
## salmon and cyan cold. [method home_window] maps every pane onto one of these
## shades (honey, amber, cream, candle) – yellow-gold, no red cast.
const WINDOW_HOME: Array[Color] = [
	Color("ffcf85"),
	Color("ffbd6a"),
	Color("ffe1b4"),
	Color("ffc679"),
]
## Window mood per building model: each model lights its panes in one of these
## (honey, cream, cool white, soft violet, mint, amber), so the city has
## buildings of different light instead of one uniform gold.
const WINDOW_MOODS: Array[Color] = [
	Color("ffcc80"),
	Color("ffeacc"),
	Color("d4e2ff"),
	Color("dcc8ff"),
	Color("c8ffe0"),
	Color("ffb868"),
]
## Second window tone of the build far stage instead of the cool one.
const WINDOW_CREAM := Color("ffe1b4")
## Window frames seen from inside: painted, dark metal, wood.
const WINDOW_FRAMES: Array[Color] = [Color("968c80"), Color("2a2730"), Color("6b4528")]
const ROOF := Color("0b0910")
const ROOF_PROP := Color("24202e")

# --- Nature and zones ---------------------------------------------------
const WATER := Color("0b2233")
const WATER_SPARK := Color("6cc7d8")
## Rain streaks (lit by the city, a little warm) and voxel snow flakes.
const RAIN := Color("b8b0a4")
const SNOW := Color("f2eee8")
## Ground mist over the water at night: cool grey, a warm one looks like mud on the blue.
const WATER_MIST := Color("5c6672")
const GRASS := Color("131c18")
## Countryside (WorldGround): field, meadow, forest, wasteland.
const FIELD := Color("1c1b11")
const MEADOW := Color("15201a")
const FOREST := Color("0c140f")
const WASTELAND := Color("1b1713")
const SAND := Color("2c2418")
const TREE_TRUNK := Color("241a14")
const TREE_LEAF := Color("1d3326")
const TREE_LEAF_ALT := Color("2c4634")
const HEDGE := Color("16281d")
const METAL := Color("38404d")
const METAL_DARK := Color("191c24")
const STONE := Color("28303c")
const QUAY := Color("a7a59d")  # concrete, as on the models of the harbour

# --- Neon -----------------------------------------------------------------
const NEON_PINK := Color("ff2fd0")
const NEON_CYAN := Color("22e7ff")
const NEON_YELLOW := Color("ffe14a")
const NEON_GREEN := Color("7cff4f")
const NEON_ORANGE := Color("ff6a2a")
const NEON_VIOLET := Color("a05cff")
const NEON_COLORS: Array[Color] = [
	NEON_PINK,
	NEON_CYAN,
	NEON_YELLOW,
	NEON_GREEN,
	NEON_ORANGE,
	NEON_VIOLET,
]
## Dark background of the neon signs as in the look reference.
const SIGN_PANEL := Color("05030a")
# --- Licht & Signale ------------------------------------------------------
## Golden rather than orange: on the violet walls orange light read as salmon.
const LAMP_WARM := Color("ffcc85")
const LAMP_COOL := Color("9fe6ff")
## Every fourth street lamp: warm white instead of cool, for a little variety.
const LAMP_SOFT := Color("ffe6c4")
const SIGNAL_RED := Color("ff2a3a")
const SIGNAL_YELLOW := Color("ffb020")
const SIGNAL_GREEN := Color("2aff8a")
const HEADLIGHT := Color("fff6dd")
const TAILLIGHT := Color("ff1830")
const BLUE_LIGHT := Color("2f6bff")

# --- Figuren --------------------------------------------------------------
const SKIN_TONES: Array[Color] = [
	Color("f3d0b5"),
	Color("e2b48f"),
	Color("c68a62"),
	Color("9a6440"),
	Color("6e4429"),
	Color("4a2c1a"),
]
const HAIR_COLORS: Array[Color] = [
	Color("1a1410"),
	Color("3b2616"),
	Color("7a4a22"),
	Color("d9b25a"),
	Color("c8c8d0"),
	Color("ff2fd0"),
	Color("22e7ff"),
	Color("a05cff"),
]
const CLOTHING: Array[Color] = [
	Color("2b2d42"),
	Color("8d1e5a"),
	Color("1e6f8d"),
	Color("3a3a3a"),
	Color("6b2fa0"),
	Color("1f7a4a"),
	Color("a0522d"),
	Color("d0d0d8"),
	Color("1a1a2a"),
	Color("b03a2e"),
]
const PHONE_GLOW := Color("9fe6ff")
const LEASH := NEON_PINK
## Opened umbrellas in the rain: dark, muted tones with a few bright ones.
const UMBRELLAS: Array[Color] = [
	Color("1d1b22"),
	Color("2b2a3a"),
	Color("3a2420"),
	Color("23332e"),
	Color("6b1f2a"),
	Color("c9a227"),
	Color("2e4a7a"),
]
const UMBRELLA_POLE := Color("8a8a8e")
const DOG_FUR: Array[Color] = [
	Color("3b2616"),
	Color("1a1410"),
	Color("e8e0d0"),
	Color("c8903a"),
	Color("8a8a92"),
]
## Ginger fur of the players' cats ([PetParts]); the other furs are [constant DOG_FUR].
const PET_FUR_GINGER := Color("a8622e")

# --- UI -------------------------------------------------------------------
const UI_TEXT := Color("e9e4ff")
const UI_TEXT_DIM := Color("8c84b0")
const UI_ACCENT := NEON_CYAN
const UI_FOCUS := NEON_PINK

## Default energy for glowing surfaces.
const GLOW_ENERGY_DEFAULT := 3.0


## Returns an HDR color (values > 1) that the glow effect picks up.
static func hdr(color: Color, energy: float = GLOW_ENERGY_DEFAULT) -> Color:
	return Color(color.r * energy, color.g * energy, color.b * energy, color.a)


## Warm window tone for a GLB pane color: stable per original color, so a
## building keeps its mix of shades.
## [model] picks the building's mood ([constant WINDOW_MOODS]); empty = gold only.
static func home_window(original: Color, model: String = "") -> Color:
	var tone := WINDOW_HOME[absi(original.to_html(false).hash()) % WINDOW_HOME.size()]
	if model.is_empty():
		return tone
	var mood := WINDOW_MOODS[absi(model.hash()) % WINDOW_MOODS.size()]
	return mood.lerp(tone, 0.25)


## Surface as in the look reference: the color is multiplied by [energy] in linear
## space and converted back to sRGB. Markings glow there without
## lighting at a low energy (white 0.55, yellow 0.7).
static func flat(color: Color, energy: float) -> Color:
	var linear := color.srgb_to_linear()
	return Color(linear.r * energy, linear.g * energy, linear.b * energy, color.a).linear_to_srgb()


# --- Color schemes of the GLB assets ---------------------------------------
# Hex values from farbschemata.json / jahreszeiten.json of the Blender packages;
# existing palette constants are reused, the rest is new here.
## Building scheme cyberpink/eisblau: bright window and accent tones.
const SCHEME_PINK_LIGHT := Color("ffb0e8")
const SCHEME_ICE_LIGHT := Color("cfefff")
const SCHEME_ICE_DARK := Color("a8c8ff")
## Building scheme giftgruen.
const SCHEME_LIME_LIGHT := Color("e8ff9a")
const SCHEME_MINT := Color("9affd0")
const SCHEME_LIME_PALE := Color("c8ff8a")
## Building scheme sonnenuntergang.
const SCHEME_SUNSET_COOL := Color("ff9a7a")
## Building scheme violettnacht.
const SCHEME_VIOLET_LIGHT := Color("d8b0ff")
const SCHEME_VIOLET_COOL := Color("8fa8ff")
## Building scheme gold.
const SCHEME_GOLD_COOL := Color("ffe8b0")
const SCHEME_GOLD_DARK := Color("ffc890")
## Seasonal foliage: spring, autumn, winter, neon night.
const LEAF_SPRING_DARK := Color("2e6a2e")
const LEAF_SPRING := Color("4a9a3a")
const LEAF_SPRING_LIGHT := Color("7ac850")
const BLOOM := Color("f8b8d8")
const LEAF_AUTUMN_DARK := Color("7a2a10")
const LEAF_AUTUMN := Color("c0541a")
const LEAF_AUTUMN_LIGHT := Color("e8a030")
const LEAF_WINTER_DARK := Color("2a3040")
const LEAF_WINTER := Color("3e4658")
const LEAF_WINTER_LIGHT := Color("8a94a8")
const LEAF_NEON_DARK := Color("1a0e36")
const LEAF_NEON := Color("2a1450")
const LEAF_NEON_LIGHT := Color("3e2070")
## Paths: park path, gravel path, forest path and their glowing edges.
const PATH_PARK := Color("2c2838")
const PATH_GRAVEL := Color("6b5d49")
const PATH_FOREST := Color("4d3b27")
const PATH_GLOW_PARK := Color("22e7ff")
const PATH_GLOW_GRAVEL := Color("b8a0ff")
const PATH_GLOW_FOREST := Color("3affb0")
## Stairs (Kronhöhe): dark stone, neon edge on every step.
const STAIRS := Color("34303f")
const STAIRS_GLOW := Color("ff4fd8")
## Bridges: dark concrete, light strip on the parapet.
const BRIDGE := Color("2a2638")
const BRIDGE_GLOW := Color("22e7ff")
## Tunnels: tube walls, amber light band, portal concrete, highlight in the underground view.
const TUNNEL_WALL := Color("17161d")
const TUNNEL_LIGHT := Color("ffc46b")
const TUNNEL_PORTAL := Color("4a4458")
const TUNNEL_SHOW := Color("ffb347")
## Tracks: ballast bed, sleepers, rails, neon edge of the bed.
const TRACK_BED := Color("1c1a26")
const TRACK_SLEEPER := Color("3a3442")
const TRACK_RAIL := Color("8c88a8")
const TRACK_GLOW := Color("ffd38a")
## Editor views ([BuildViews]): stages light up from dark blue over cyan and yellow to
## near white, so they stay apart by brightness alone (red-green weakness, dark ground).
const VIEW_STEPS: Array[Color] = [
	Color("1d3f86"), Color("1fb4d8"), Color("ffd23a"), Color("f6efff")
]
const VIEW_OVER := Color("ff4fd8")
const VIEW_SINK := NEON_VIOLET
const VIEW_FLOW_LOW := Color("16346e")
const VIEW_FLOW_HIGH := Color("c8f8ff")
const VIEW_CONTOUR := Color("6fd8ff")
const VIEW_CONTOUR_MAJOR := Color("eae4ff")
const VIEW_WATERLINE := WATER_SPARK
const VIEW_NONE := Color("4a4560")
## Quarter view: no red or orange, neighbours differ in brightness ([method ViewCatalog.quarter_color]).
const VIEW_QUARTER_HEX := "2f5fd0 ffe14a 6a3fb0 7cff4f 1f8f8a e8e4ff a05cff 8fe8ff 3c4fa0 c8ff8a d8b0ff"
