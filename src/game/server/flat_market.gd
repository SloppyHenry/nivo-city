class_name FlatMarket
extends RefCounted
## The property market of the city for the phone app "Immobilien": every enterable building
## with apartments (door counts from `einheiten.json`), its location, and per apartment the
## offer from Rust (cut, price, NPC owner and tenant) overlaid with the players' property.

const UNITS := "res://resources/interiors/einheiten.json"
const NATIVE := &"InteriorPlanNative"
## Readable location per building group.
const AREAS := {
	"altstadt": "Altstadt",
	"hinterhoefe": "Hinterhöfe",
	"slums": "Slums",
	"hochhaeuser": "Hochhausviertel",
	"wolkenkratzer": "Bankenviertel",
	"broadway": "Broadway",
	"bahnhofsviertel": "Bahnhofsviertel",
	"kulturmeile": "Kulturmeile",
	"haeuser": "Wohnviertel",
	"stadtbauten": "Innenstadt",
	"oeffentlich": "Innenstadt",
	"wahrzeichen": "Innenstadt",
}

static var _counts: Dictionary = {}

## {haus, modell, lage, x, z, zaehlung: PackedInt32Array}.
var houses: Array[Dictionary] = []
var _offers: Dictionary = {}


## Doors per floor of every model; read once.
static func _units() -> Dictionary:
	if _counts.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(UNITS))
		_counts = data if data is Dictionary else {}
	return _counts


## Apartment doors per floor of [param model_key], a whole house as minus its storeys; [] for
## models without.
static func doors_of(model_key: String) -> PackedInt32Array:
	return PackedInt32Array(_units().get(model_key, []))


static func of(placements: Array[GlbPlacement]) -> FlatMarket:
	var market := FlatMarket.new()
	var data := _units()
	for p: GlbPlacement in placements:
		var key := "%s/%s" % [p.group, p.model]
		if not data.has(key) or not FlatDoors.has_flats(key):
			continue
		var counts := doors_of(key)
		(
			market
			. houses
			. append(
				{
					"haus": InteriorGame.site_id(key, p.transform),
					"modell": p.model.capitalize(),
					"schluessel": key,
					"lage": str(AREAS.get(p.group, p.group.capitalize())),
					"x": p.transform.origin.x,
					"z": p.transform.origin.z,
					"zaehlung": counts,
				}
			)
		)
	return market


## Apartments of [param house_id], each {adresse, stock, nr, name, zimmer, flaeche, preis,
## miete, besitzer, firma, stand, mieter, zu_verkaufen, wer} for [param me].
func flats(core: ServerCore, house_id: String, me: String) -> Array:
	var house := _house(house_id)
	if house.is_empty() or not ClassDB.class_exists(NATIVE):
		return []
	if not _offers.has(house_id):
		_offers[house_id] = ClassDB.class_call_static(
			NATIVE, &"house_offers", house_id, house["zaehlung"]
		)
	var sold := FlatDesk.sold_in(core, house_id)
	var out: Array = []
	for o: Dictionary in _offers[house_id]:
		var flat := o.duplicate()
		flat["wer"] = FlatInfo.NPC
		var s: Variant = sold.get(o["adresse"])
		if s is Dictionary:
			flat.merge(s as Dictionary, true)
			flat["wer"] = FlatInfo.MINE if s["besitzer_id"] == me else FlatInfo.OTHER
			flat["zu_verkaufen"] = false
		out.append(flat)
	return out


## Every building: {haus, modell, lage, x, z, etagen, wohnungen, frei, vermietet, selbst,
## spieler, mein, ab_preis}. Prices and counts per building are computed once.
func overview(core: ServerCore, me: String) -> Array:
	var out: Array = []
	for h: Dictionary in houses:
		var row := {"frei": 0, "vermietet": 0, "selbst": 0, "spieler": 0, "mein": 0, "ab_preis": 0}
		for f: Dictionary in flats(core, str(h["haus"]), me):
			if f["wer"] != FlatInfo.NPC:
				row["spieler"] += 1
				row["mein"] += 1 if f["wer"] == FlatInfo.MINE else 0
			elif f["stand"] == "leer":
				row["frei"] += 1
			elif f["stand"] == "vermietet":
				row["vermietet"] += 1
			else:
				row["selbst"] += 1
			if bool(f["zu_verkaufen"]) and (row["ab_preis"] == 0 or f["preis"] < row["ab_preis"]):
				row["ab_preis"] = int(f["preis"])
		for k: String in ["haus", "modell", "schluessel", "lage", "x", "z"]:
			row[k] = h[k]
		var counts: PackedInt32Array = h["zaehlung"]
		var whole := counts.size() == 1 and counts[0] < 0
		row["haus_ganz"] = 1 if whole else 0
		row["etagen"] = -counts[0] if whole else counts.size() - 1
		row["wohnungen"] = (
			1 if whole else Array(counts).reduce(func(a: int, b: int) -> int: return a + b, 0)
		)
		out.append(row)
	return out


func _house(house_id: String) -> Dictionary:
	for h: Dictionary in houses:
		if h["haus"] == house_id:
			return h
	return {}
