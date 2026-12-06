class_name CityQuarters
extends RefCounted
## Quarters: profiles within the city areas for [BlockBuildingPlanner].
## A block belongs to the first quarter of its area whose circle contains its
## center; otherwise the area applies without weights (all models 1).
## Profile: "weights" (model -> weight, 0 = never), "anchors" (large buildings,
## at most one per block, placed before the round-robin fill). Pure data + choice.

const QUARTERS: Array[Dictionary] = [
	{
		"name": "Hochhauskern",
		"area": "TÜRMEVIERTEL",
		"center": Vector2(30, -110),
		"radius": 200.0,
		"weights":
		{
			"hochhaeuser/artdeco": 4.0,
			"hochhaeuser/buero_glas": 4.0,
			"hochhaeuser/versetzt": 3.0,
			"hochhaeuser/podium": 3.0,
			"hochhaeuser/schlank": 0.2,
			"hochhaeuser/wohnturm": 0.5,
			"hochhaeuser/mt_stufe": 3.0,
			"hochhaeuser/mt_eck": 3.0,
			"hochhaeuser/mt_scheibe": 3.0,
			"hochhaeuser/mt_kasten": 3.0,
			"hochhaeuser/mt_nadel": 2.0,
		},
		"anchors":
		[
			"wolkenkratzer/wk_nadel",
			"wolkenkratzer/wk_glas",
			"wolkenkratzer/wk_staffel",
			"wolkenkratzer/wk_zwilling",
			"wolkenkratzer/wk_schlank",
			"wolkenkratzer/wk_antenne",
		],
		"anchor_chance": 0.95,
		"anchor_max": 4,
	},
	{
		"name": "Türmerand",
		"area": "TÜRMEVIERTEL",
		"center": Vector2(0, -66),
		"radius": 500.0,
		"weights":
		{
			"hochhaeuser/schlank": 0.3,
			"hochhaeuser/mt_schmal": 2.0,
			"hochhaeuser/mt_wohn": 2.0,
			"hochhaeuser/mt_loft": 2.0,
			"hochhaeuser/wohnturm": 2.0,
		},
	},
	{
		"name": "Hotelmeile",
		"area": "BAHNHOFSVIERTEL",
		"center": Vector2(0, 282),
		"radius": 130.0,
		"weights":
		{
			"bahnhofsviertel/hotel_komet": 3.0,
			"bahnhofsviertel/hotel_luna": 3.0,
			"bahnhofsviertel/hotel_orbit": 3.0,
			"bahnhofsviertel/pfandhaus": 2.0,
			"bahnhofsviertel/imbiss_zeile": 2.0,
			"stadtbauten/buero_mittel": 0.3,
		},
		"anchors": ["bahnhofsviertel/spielhalle", "bahnhofsviertel/motel"],
	},
	{
		"name": "Theaterviertel",
		"area": "KULTURMEILE",
		"center": Vector2(-60, -380),
		"radius": 330.0,
		"weights":
		{
			"kulturmeile/galerie": 3.0,
			"kulturmeile/cafe": 3.0,
			"kulturmeile/jazzclub": 2.0,
			"stadtbauten/buero_mittel": 0.3,
		},
		"anchors": ["kulturmeile/theater", "kulturmeile/oper_klein", "kulturmeile/rathaus_klein"],
	},
	{
		"name": "Hafenkante",
		"area": "ALTSTADT",
		"center": Vector2(-410, -20),
		"radius": 90.0,
		"weights": {"haeuser/stadthaus_wohnen": 0.3, "altstadt/haus_hoch": 0.3},
		"anchors": ["industrie/portalkran", "stadtbauten/lagerhalle", "industrie/containerstapel"],
		"anchor_chance": 0.95,
	},
	{
		"name": "Marktviertel",
		"area": "ALTSTADT",
		"center": Vector2(-300, -60),
		"radius": 100.0,
		"weights":
		{
			"altstadt/haus_baecker": 3.0,
			"altstadt/haus_bar": 3.0,
			"altstadt/haus_buch": 3.0,
			"haeuser/stadthaus_laden": 3.0,
			"haeuser/stadthaus_wohnen": 0.5,
		},
	},
	{
		"name": "Schwerindustrie",
		"area": "INDUSTRIE",
		"center": Vector2(340, -130),
		"radius": 400.0,
		"weights":
		{
			"stadtbauten/lagerhalle": 2.0,
			"stadtbauten/halle_kuehl": 2.0,
			"stadtbauten/halle_werkstatt": 2.0,
		},
		"anchors":
		[
			"werkviertel/gasometer",
			"werkviertel/silos",
			"werkviertel/fabrik_shed",
			"werkviertel/umspannwerk",
			"werkviertel/schornstein",
			"industrie/walzwerk",
		],
	},
	{
		"name": "Kraftwerk und Hütten",
		"area": "INDUSTRIE_OST",
		"center": Vector2(1200, 0),
		"radius": 900.0,
		"anchors":
		[
			"industrie/kuehlturm",
			"industrie/walzwerk",
			"werkviertel/gasometer",
			"werkviertel/schornstein",
			"werkviertel/silos",
		],
		"anchor_chance": 0.5,
	},
]
## Shop buildings: more often at square and island fronts (factor [constant SHOP_BOOST]).
const SHOPS: PackedStringArray = [
	"haeuser/stadthaus_laden",
	"altstadt/haus_baecker",
	"altstadt/haus_bar",
	"altstadt/haus_buch",
	"kulturmeile/cafe",
	"kulturmeile/plattenladen",
	"kulturmeile/galerie",
	"stadtbauten/diner",
	"bahnhofsviertel/imbiss_zeile",
	"bahnhofsviertel/pfandhaus",
]
const SHOP_BOOST := 4.0
## Corner buildings per area: at the first spot of an edge after a block corner.
const CORNERS: Dictionary = {
	"ALTSTADT": ["altstadt/eckhaus_90", "stadtbauten/altbau_eck"],
	"KULTURMEILE": ["stadtbauten/altbau_eck"],
}
## Anchor building per block with this probability; per model at most this often city-wide.
const ANCHOR_CHANCE := 0.6
const ANCHOR_MAX := 3


static func quarter_at(area: String, p: Vector2) -> Dictionary:
	for q: Dictionary in QUARTERS:
		if q["area"] == area and p.distance_to(q["center"]) <= float(q["radius"]):
			return q
	return {}


## All models that only come via quarters/corners (for the rectangle list).
static func extra_models() -> Array:
	var out: Array = []
	for q: Dictionary in QUARTERS:
		out.append_array(q.get("anchors", []))
	for list: Array in CORNERS.values():
		out.append_array(list)
	return out


static func weight(q: Dictionary, key: String, shop_front: bool) -> float:
	var w := float((q.get("weights", {}) as Dictionary).get(key, 1.0))
	if shop_front and SHOPS.has(key):
		w *= SHOP_BOOST
	return w


## Shuffles [arr] with [rng] (Array.shuffle() uses the global random source: then
## the city would look different on every start, and editor and game would differ).
static func shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## [keys] in weighted drawn order (without replacement, weight 0 is dropped).
static func weighted_order(keys: Array, weights: Array, rng: RandomNumberGenerator) -> Array:
	var ks: Array = []
	var ws: Array = []
	for i: int in keys.size():
		if float(weights[i]) > 0.0:
			ks.append(keys[i])
			ws.append(float(weights[i]))
	var out: Array = []
	while not ks.is_empty():
		var total := 0.0
		for w: float in ws:
			total += w
		var r := rng.randf() * total
		var i := 0
		while i < ws.size() - 1 and r >= float(ws[i]):
			r -= float(ws[i])
			i += 1
		out.append(ks[i])
		ks.remove_at(i)
		ws.remove_at(i)
	return out
