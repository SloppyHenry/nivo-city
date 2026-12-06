class_name CityModelLists
extends RefCounted
## Which GLB models ("group/model") go into which city area
## ([BlockBuildingPlanner]). Pure data; add new deliveries here.

## Slums: huts, container homes, stalls.
const SLUM_MODELS: Array = [
	"slums/huette_klein",
	"slums/huette_anbau",
	"slums/huette_zwei",
	"slums/huette_laden",
	"slums/container_2",
	"slums/container_3",
	"slums/container_4",
	"slums/garkueche",
	"slums/marktstand",
	"slums/budenzeile",
]
## Prefab housing blocks (map: Südstadt).
const HOUSING_MODELS: Array = [
	"hochhaeuser/mt_wohn",
	"hochhaeuser/wohnturm",
	"hochhaeuser/mt_loft",
	"haeuser/stadthaus_wohnen",
	"stadtbauten/supermarkt",
]
## Industry (halls and more). Large buildings also as anchors in [CityQuarters].
const INDUSTRY_MODELS: Array = [
	"stadtbauten/lagerhalle",
	"stadtbauten/halle_kuehl",
	"stadtbauten/halle_werkstatt",
	"industrie/lkw_umschlag",
	"industrie/containerstapel",
	"industrie/schrottplatz",
	"industrie/tanklager",
	"industrie/chemiewerk",
	"industrie/giesserei",
]
const DOCK_MODELS: Array = [
	"stadtbauten/lagerhalle",
	"stadtbauten/halle_kuehl",
	"industrie/containerstapel",
	"industrie/portalkran",
	"industrie/lkw_umschlag",
]
const SLUM_INNER: Array = ["slums/huette_klein", "slums/container_2", "slums/marktstand"]

## Models per area, round-robin along the block edges; areas without an entry stay empty.
## Large single buildings and corner buildings come via [CityQuarters] (anchors, corners).
const AREA_MODELS: Dictionary = {
	"TÜRMEVIERTEL":
	[
		"hochhaeuser/artdeco",
		"hochhaeuser/buero_glas",
		"hochhaeuser/hotel_neon",
		"hochhaeuser/podium",
		"hochhaeuser/schlank",
		"hochhaeuser/versetzt",
		"hochhaeuser/wohnturm",
		"stadtbauten/kaufhaus",
		"hochhaeuser/mt_eck",
		"hochhaeuser/mt_scheibe",
		"hochhaeuser/mt_kasten",
		"hochhaeuser/mt_stufe",
		"hochhaeuser/mt_wohn",
		"hochhaeuser/mt_schmal",
		"hochhaeuser/mt_loft",
		"hochhaeuser/mt_nadel",
	],
	"KULTURMEILE":
	[
		"stadtbauten/kino",
		"stadtbauten/gruenderzeit",
		"stadtbauten/diner",
		"stadtbauten/buero_mittel",
		"kulturmeile/galerie",
		"kulturmeile/cafe",
		"kulturmeile/plattenladen",
		"kulturmeile/jazzclub",
		"kulturmeile/kunstschule",
	],
	"ALTSTADT":
	[
		"haeuser/stadthaus_laden",
		"haeuser/stadthaus_wohnen",
		"stadtbauten/gruenderzeit",
		"altstadt/haus_schmal",
		"altstadt/haus_baecker",
		"altstadt/haus_bar",
		"altstadt/haus_buch",
		"altstadt/haus_erker",
		"altstadt/haus_fachwerk",
		"altstadt/haus_hoch",
		"altstadt/haus_mansard",
		"altstadt/haus_durchfahrt",
	],
	"INDUSTRIE": INDUSTRY_MODELS,
	"WOHNBLOCKS": HOUSING_MODELS,
	"SLUMS": SLUM_MODELS,
	# Regions outside the square (outline from the world map)
	"INDUSTRIE_OST": INDUSTRY_MODELS,
	"VELAHAFEN": DOCK_MODELS,
	"BLECHVIERTEL": SLUM_MODELS,
	"BRUECKENVIERTEL": SLUM_MODELS,
	"SUEDSTADT": HOUSING_MODELS,
	"BAHNHOFSVIERTEL":
	[
		"hochhaeuser/hotel_neon",
		"stadtbauten/buero_mittel",
		"stadtbauten/kaufhaus",
		"stadtbauten/diner",
		"haeuser/stadthaus_laden",
		"stadtbauten/parkhaus",
		"bahnhofsviertel/hotel_komet",
		"bahnhofsviertel/hotel_luna",
		"bahnhofsviertel/hotel_orbit",
		"bahnhofsviertel/pfandhaus",
		"bahnhofsviertel/imbiss_zeile",
		"hochhaeuser/mt_wohn",
		"hochhaeuser/mt_loft",
	],
}
## Block interior (inner rings of large blocks); if an area is missing: [constant AREA_MODELS].
const INNER_MODELS: Dictionary = {
	"INDUSTRIE":
	[
		"hinterhoefe/werkhof",
		"hinterhoefe/hinterhaus",
		"hinterhoefe/garage_box",
		"hinterhoefe/hof",
	],
	"SLUMS": SLUM_INNER,
	"BLECHVIERTEL": SLUM_INNER,
	"BRUECKENVIERTEL": SLUM_INNER,
	"WOHNBLOCKS": ["hinterhoefe/hof", "hinterhoefe/garage_box"],
	"SUEDSTADT": ["hinterhoefe/hof", "hinterhoefe/garage_box"],
	"INDUSTRIE_OST": ["hinterhoefe/werkhof", "industrie/containerstapel", "hinterhoefe/garage_box"],
	"VELAHAFEN": ["industrie/containerstapel", "hinterhoefe/werkhof"],
	"BAHNHOFSVIERTEL": ["hinterhoefe/hinterhaus", "hinterhoefe/garage_box", "hinterhoefe/hof"],
	"KULTURMEILE": ["hinterhoefe/hinterhaus", "hinterhoefe/hof", "hinterhoefe/garage_box"],
	"ALTSTADT": ["hinterhoefe/hinterhaus", "hinterhoefe/hof", "hinterhoefe/garage_box"],
}
## Landmarks and public buildings per area, one each (first in the largest
## block that fits). Opera and city hall stand in the culture forum (large block on the
## culture mile, center in the tower district rectangle).
const LANDMARKS: Dictionary = {
	"KULTURMEILE": ["wahrzeichen/museum", "wahrzeichen/konzerthaus", "wahrzeichen/bibliothek"],
	"TÜRMEVIERTEL": ["wahrzeichen/oper", "wahrzeichen/rathaus", "oeffentlich/krankenhaus"],
	"ALTSTADT": ["oeffentlich/kirche", "oeffentlich/schule"],
	"BAHNHOFSVIERTEL": ["oeffentlich/polizei", "oeffentlich/post"],
	"INDUSTRIE": ["oeffentlich/feuerwache"],
}
## Landmarks at fixed spots outside blocks: center (xz), facing of the
## front, area, count, offset per further piece. The main station stands
## at the track apron south of the station square (0, 282; radius 18 m) and faces
## the square; behind it 8 platform modules of 20 m each to the south (tracks in the
## template on the module's `gleise_x_m`).
const FIXED: Dictionary = {
	"wahrzeichen/hauptbahnhof":
	[Vector2(0, 330), Vector2(0, -1), "BAHNHOFSVIERTEL", 1, Vector2.ZERO],
	"wahrzeichen/bahnsteige":
	[Vector2(0, 366.5), Vector2(0, -1), "BAHNHOFSVIERTEL", 8, Vector2(0, 20)],
}
## At most this often per block (single buildings that look odd in a row).
const MAX_PER_BLOCK: Dictionary = {
	"slums/container_2": 1,
	"slums/container_3": 1,
	"slums/container_4": 1,
	"stadtbauten/diner": 1,
	"stadtbauten/tankstelle": 1,
	"stadtbauten/kino": 1,
	"stadtbauten/supermarkt": 2,
	"kulturmeile/theater": 1,
	"kulturmeile/oper_klein": 1,
	"kulturmeile/rathaus_klein": 1,
	"altstadt/haus_durchfahrt": 1,
	"werkviertel/silos": 1,
	"werkviertel/gasometer": 1,
	"werkviertel/schornstein": 1,
	"werkviertel/fabrik_shed": 1,
	"werkviertel/umspannwerk": 1,
	"bahnhofsviertel/motel": 1,
	"bahnhofsviertel/spielhalle": 1,
	"hinterhoefe/werkhof": 1,
	"hinterhoefe/hof": 1,
	"hinterhoefe/garage_box": 3,
	"hochhaeuser/mt_loft": 2,
	"hochhaeuser/mt_nadel": 2,
	"hochhaeuser/mt_schmal": 3,
	"industrie/tanklager": 1,
	"industrie/chemiewerk": 1,
	"industrie/giesserei": 1,
	"industrie/schrottplatz": 1,
	"industrie/portalkran": 1,
	"industrie/kuehlturm": 1,
	"industrie/walzwerk": 1,
	"slums/garkueche": 2,
	"slums/marktstand": 2,
	"slums/budenzeile": 1,
}

## Rare models: weight factor when drawing (the containers all carry the
## "HAFENBLICK" sign).
const RARE: Dictionary = {
	"slums/container_2": 0.2,
	"slums/container_3": 0.2,
	"slums/container_4": 0.2,
}
## Largest setback from the street (m) per area: lots with
## varying distance and a front yard instead of straight rows.
const SETBACK: Dictionary = {
	"SLUMS": 3.0,
	"BLECHVIERTEL": 3.0,
	"BRUECKENVIERTEL": 3.0,
	"WOHNBLOCKS": 4.0,
	"SUEDSTADT": 5.0,
}
