class_name NeonPalette
extends RefCounted
## Zentrale Farbpalette der Stadt.
##
## Regel: Außerhalb dieser Datei werden KEINE Farbliterale verwendet.
## Leuchtende Farben (Neon, Lampen, Fenster) werden über [method hdr] mit einem
## Energie-Faktor > 1 versehen, damit der Glow der WorldEnvironment greift.

# --- Umgebung -------------------------------------------------------------
const NIGHT_SKY := Color("07040f")
const FOG := Color("1a0b33")
const AMBIENT := Color("2a2150")
## Himmelanteil des Umgebungslichts wie im Mockup (Hemisphärenlicht oben).
const AMBIENT_SKY := Color("4a3a90")
const MOON := Color("e8e2ff")
## Heller Streifen am Horizont; Bergkämme heben sich davor als Silhouette ab.
const HORIZON_GLOW := Color("2e1a5c")

# --- Boden & Straße -------------------------------------------------------
const ASPHALT := Color("15131d")
const SIDEWALK := Color("2a2536")
const CURB := Color("3a3448")
const MARKING_WHITE := Color("bbbbcc")
const MARKING_YELLOW := Color("e0b830")

# --- Gebäude ---------------------------------------------------------------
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
const ROOF := Color("0b0910")
const ROOF_PROP := Color("24202e")

# --- Natur und Zonen ----------------------------------------------------
const WATER := Color("0b2233")
const WATER_EDGE := Color("17374d")
const WATER_SPARK := Color("6cc7d8")
const GRASS := Color("131c18")
const GRASS_EDGE := Color("223028")
const POND := Color("10283a")
const TRAIL := Color("2b2620")
const SAND := Color("2c2418")
const TREE_TRUNK := Color("241a14")
const TREE_LEAF := Color("1d3326")
const TREE_LEAF_ALT := Color("2c4634")
const HEDGE := Color("16281d")
const FIELD_LOW := Color("221c12")
const FIELD_ROW := Color("141009")
const FIELD_HIGH := Color("322618")
const BARN := Color("3a171f")
const BRICK := Color("23262e")
const METAL := Color("38404d")
const METAL_DARK := Color("191c24")
const STONE := Color("28303c")
const SITE := Color("2a222c")
## ferne Skyline und Huegel des Horizonts.
const SKYLINE := Color("121726")
const HILL := Color("202838")
const HILL_EDGE := Color("2a3849")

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
## Dunkler Hintergrund der Neonschilder wie im Mockup.
const SIGN_PANEL := Color("05030a")

# --- Licht & Signale ------------------------------------------------------
const LAMP_WARM := Color("ffc070")
const LAMP_COOL := Color("9fe6ff")
const SIGNAL_RED := Color("ff2a3a")
const SIGNAL_YELLOW := Color("ffb020")
const SIGNAL_GREEN := Color("2aff8a")
const HEADLIGHT := Color("fff6dd")
const TAILLIGHT := Color("ff1830")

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
const DOG_FUR: Array[Color] = [
	Color("3b2616"),
	Color("1a1410"),
	Color("e8e0d0"),
	Color("c8903a"),
	Color("8a8a92"),
]

# --- UI -------------------------------------------------------------------
const UI_TEXT := Color("e9e4ff")
const UI_TEXT_DIM := Color("8c84b0")
const UI_ACCENT := NEON_CYAN
const UI_FOCUS := NEON_PINK

## Standard-Energie für leuchtende Flächen.
const GLOW_ENERGY_DEFAULT := 3.0


## Liefert eine HDR-Farbe (Werte > 1), die vom Glow-Effekt erfasst wird.
static func hdr(color: Color, energy: float = GLOW_ENERGY_DEFAULT) -> Color:
	return Color(color.r * energy, color.g * energy, color.b * energy, color.a)


## Fläche wie im Mockup: die Farbe wird im linearen Raum mit [energy]
## multipliziert und zurück nach sRGB gedreht. Markierungen leuchten dort
## ohne Beleuchtung mit kleiner Energie (Weiß 0,55, Gelb 0,7).
static func flat(color: Color, energy: float) -> Color:
	var linear := color.srgb_to_linear()
	return Color(linear.r * energy, linear.g * energy, linear.b * energy, color.a).linear_to_srgb()


# --- Wasser der großen Welt (W1.4) ------------------------------------------
## Kühlsee der Sperrzone: leuchtet nachts grün. Gischt und Schleier des Falls.
const WATER_TOXIC := Color("3dff5e")
const WATER_FOAM := Color("dff6ff")
const WATER_FALL := Color("9fe6ff")

# --- Terrain der großen Welt (W1.2) ------------------------------------------
## Fels an steilen Hängen (über 35 Grad) und Schnee über 1650 m über Meer.
const TERRAIN_ROCK := Color("3f4a5a")
const TERRAIN_SNOW := Color("b9c8dd")
## Höhenlinien im Gelände (alle 50 m) und die kräftigere Linie alle 250 m.
const CONTOUR := Color("6a3cff")
const CONTOUR_MAJOR := Color("22e7ff")
## Die Terrain-Farben je Landnutzung, Index wie in `LandUseMap.Use`:
## GRASS, FIELD, MEADOW, FOREST, DEAD_FOREST, WASTE, SALT, WATER, DISTRICT.
const TERRAIN_COLORS: Array[Color] = [
	GRASS,
	FIELD_LOW,
	GRASS_EDGE,
	TREE_LEAF,
	TREE_TRUNK,
	SITE,
	SAND,
	WATER,
	SIDEWALK,
]

# --- Landschaft der großen Welt (W3) ---------------------------------------
## Heuballen auf Feldern; tote Baumkrone in der Sperrzone.
const HAY := Color("7a6030")
const TREE_DEAD := Color("2a241c")

# --- Farbschemata der GLB-Assets (A0.5) ------------------------------------
# Hex-Werte aus farbschemata.json / jahreszeiten.json der Blender-Pakete;
# vorhandene Palette-Konstanten werden wiederverwendet, Rest neu hier.
## Gebäudeschema cyberpink/eisblau: helle Fenster- und Akzenttöne.
const SCHEME_PINK_LIGHT := Color("ffb0e8")
const SCHEME_ICE_LIGHT := Color("cfefff")
const SCHEME_ICE_DARK := Color("a8c8ff")
## Gebäudeschema giftgruen.
const SCHEME_LIME_LIGHT := Color("e8ff9a")
const SCHEME_MINT := Color("9affd0")
const SCHEME_LIME_PALE := Color("c8ff8a")
## Gebäudeschema sonnenuntergang.
const SCHEME_SUNSET_COOL := Color("ff9a7a")
## Gebäudeschema violettnacht.
const SCHEME_VIOLET_LIGHT := Color("d8b0ff")
const SCHEME_VIOLET_COOL := Color("8fa8ff")
## Gebäudeschema gold.
const SCHEME_GOLD_COOL := Color("ffe8b0")
const SCHEME_GOLD_DARK := Color("ffc890")
## Saisonlaub: Frühling, Herbst, Winter, Neonnacht.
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
