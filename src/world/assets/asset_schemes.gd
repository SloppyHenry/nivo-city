class_name AssetSchemes
extends RefCounted
## Farbschemata der GLB-Assets als GDScript-Tabellen (A0.5): Schema-Name ->
## Rolle -> NeonPalette-Konstante. Port von farbschemata.json (7 Gebäude-
## schemata) und jahreszeiten.json (6 Saison-Schemata) der Blender-Pakete.
## Fehlende Rolle = Originalfarbe; leeres Schema ("original", "sommer") setzt zurück.

## Gebäudeschemata (Rollen: neon_haupt, neon_akzent, fenster_warm/kuehl/magenta).
const BUILDING_SCHEMES: Dictionary = {
	&"original": {},
	&"cyberpink":
	{
		&"neon_haupt": NeonPalette.NEON_PINK,
		&"neon_akzent": NeonPalette.NEON_CYAN,
		&"fenster_warm": NeonPalette.SCHEME_PINK_LIGHT,
		&"fenster_kuehl": NeonPalette.WINDOW_COOL,
		&"fenster_magenta": NeonPalette.WINDOW_MAGENTA,
	},
	&"eisblau":
	{
		&"neon_haupt": NeonPalette.NEON_CYAN,
		&"neon_akzent": NeonPalette.LAMP_COOL,
		&"fenster_warm": NeonPalette.SCHEME_ICE_LIGHT,
		&"fenster_kuehl": NeonPalette.WINDOW_COOL,
		&"fenster_magenta": NeonPalette.SCHEME_ICE_DARK,
	},
	&"giftgruen":
	{
		&"neon_haupt": NeonPalette.NEON_GREEN,
		&"neon_akzent": NeonPalette.NEON_YELLOW,
		&"fenster_warm": NeonPalette.SCHEME_LIME_LIGHT,
		&"fenster_kuehl": NeonPalette.SCHEME_MINT,
		&"fenster_magenta": NeonPalette.SCHEME_LIME_PALE,
	},
	&"sonnenuntergang":
	{
		&"neon_haupt": NeonPalette.NEON_ORANGE,
		&"neon_akzent": NeonPalette.NEON_PINK,
		&"fenster_warm": NeonPalette.LAMP_WARM,
		&"fenster_kuehl": NeonPalette.WINDOW_WARM,
		&"fenster_magenta": NeonPalette.SCHEME_SUNSET_COOL,
	},
	&"violettnacht":
	{
		&"neon_haupt": NeonPalette.NEON_VIOLET,
		&"neon_akzent": NeonPalette.NEON_PINK,
		&"fenster_warm": NeonPalette.SCHEME_VIOLET_LIGHT,
		&"fenster_kuehl": NeonPalette.SCHEME_VIOLET_COOL,
		&"fenster_magenta": NeonPalette.WINDOW_MAGENTA,
	},
	&"gold":
	{
		&"neon_haupt": NeonPalette.NEON_YELLOW,
		&"neon_akzent": NeonPalette.NEON_ORANGE,
		&"fenster_warm": NeonPalette.WINDOW_WARM,
		&"fenster_kuehl": NeonPalette.SCHEME_GOLD_COOL,
		&"fenster_magenta": NeonPalette.SCHEME_GOLD_DARK,
	},
}

## Saisonschemata (Rollen: laub_dunkel, laub, laub_hell, bluete, lichter, neon_akzent).
const SEASON_SCHEMES: Dictionary = {
	&"sommer": {},
	&"fruehling":
	{
		&"laub_dunkel": NeonPalette.LEAF_SPRING_DARK,
		&"laub": NeonPalette.LEAF_SPRING,
		&"laub_hell": NeonPalette.LEAF_SPRING_LIGHT,
		&"bluete": NeonPalette.BLOOM,
	},
	&"herbst":
	{
		&"laub_dunkel": NeonPalette.LEAF_AUTUMN_DARK,
		&"laub": NeonPalette.LEAF_AUTUMN,
		&"laub_hell": NeonPalette.LEAF_AUTUMN_LIGHT,
	},
	&"winter":
	{
		&"laub_dunkel": NeonPalette.LEAF_WINTER_DARK,
		&"laub": NeonPalette.LEAF_WINTER,
		&"laub_hell": NeonPalette.LEAF_WINTER_LIGHT,
		&"bluete": NeonPalette.LEAF_WINTER_LIGHT,
	},
	&"neonnacht":
	{
		&"laub_dunkel": NeonPalette.LEAF_NEON_DARK,
		&"laub": NeonPalette.LEAF_NEON,
		&"laub_hell": NeonPalette.LEAF_NEON_LIGHT,
		&"lichter": NeonPalette.NEON_CYAN,
		&"neon_akzent": NeonPalette.NEON_PINK,
	},
	&"festlich":
	{
		&"lichter": NeonPalette.LAMP_WARM,
		&"neon_akzent": NeonPalette.NEON_YELLOW,
	},
}


## Alle Schemata: Gebäude + Saison zusammen.
static func all_schemes() -> Dictionary:
	var out := {}
	for source: Dictionary in [BUILDING_SCHEMES, SEASON_SCHEMES]:
		for name: Variant in source:
			out[name] = source[name]
	return out


## Alle Schema-Namen (inkl. "original").
static func names() -> PackedStringArray:
	var out := PackedStringArray()
	for name: Variant in all_schemes():
		out.append(String(name))
	return out


## Das Schema zu [name]; "original" und unbekannt = leer (setzt zurück).
static func by_name(name: String) -> Dictionary:
	return all_schemes().get(StringName(name), {})
