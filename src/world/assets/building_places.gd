class_name BuildingPlaces
extends RefCounted
## Seats, beds and basins of a house: the root extras `plaetze_json` and `wasser_json` of its
## GLB (Blender metres, like `eingaenge_json`). [BuildingMeta] stores them, so the server and
## every client number the same places without opening the model. Read them with
## [method seats] and [method basins].

const SEATS := "plaetze_json"
const WATER := "wasser_json"
const SEAT := "sitz"
const BED := "liege"
## Reclined with the legs up (cinema): `pos` is where the figure of [constant RECLINE_CLIP] is.
const RECLINED := "liegesitz"
const RECLINE_CLIP := "sonnenliege-loop"
const ARTS: PackedStringArray = [SEAT, BED, RECLINED]
## What a seat can be played at (`instrument`), stored by number; 0 = a seat like any other.
const INSTRUMENTS: PackedStringArray = ["", "orgel", "klavier"]

## Models that are no houses ([BuildingMeta] leaves them out) but have seats: file with the
## text of [method encode], written by `tools/dev/arena_plaetze.gd`.
const OWN_FILES := {Arena.MODEL: "res://resources/world/arena_plaetze.json"}
## Benches, tables and stops along the streets: model -> text of [method encode], written by
## `tools/dev/props/street_seats.py`.
const STREET_FILE := "res://resources/world/sitzplaetze_strasse.json"

static var _seats: Dictionary[String, Array] = {}
static var _basins: Dictionary[String, Array] = {}
static var _street := {}


## Places to sit or lie in house [param key] ("group/model"), in Godot model space: {art, pos
## (on the cushion), rot (degrees about y, 0 looks to -z; on beds from head to feet), etage,
## instrument ([constant INSTRUMENTS], only if it has one)}.
static func seats(key: String) -> Array:
	if not _seats.has(key):
		var text := str(BuildingMeta.record_of(key).get("plaetze", ""))
		if OWN_FILES.has(key):
			text = FileAccess.get_file_as_string(OWN_FILES[key])
		elif _street_seats().has(key):
			text = _street_seats()[key]
		_seats[key] = decode_seats(text)
		for s: Dictionary in _seats[key]:
			s["pos"] = HarbourModels.moved(key, s["pos"])
	return _seats[key]


static func _street_seats() -> Dictionary:
	if _street.is_empty():
		_street = JSON.parse_string(FileAccess.get_file_as_string(STREET_FILE))
	return _street


## Basins of house [param key] in Godot model space: {art, etage, umriss (PackedVector2Array,
## x and z), spiegel, grund (heights)}.
static func basins(key: String) -> Array:
	if not _basins.has(key):
		_basins[key] = decode_basins(str(BuildingMeta.record_of(key).get("wasser", "")))
	return _basins[key]


## Puts places in for [param key] by hand (tests and picture scenes), from the raw extras.
static func use(key: String, seats_json: String, water_json: String) -> void:
	var rec := encode({SEATS: seats_json, WATER: water_json})
	_seats[key] = decode_seats(str(rec.get("plaetze", "")))
	_basins[key] = decode_basins(str(rec.get("wasser", "")))


static func clear() -> void:
	_seats.clear()
	_basins.clear()


## What [BuildingMeta] stores for the root [param extras]: "plaetze" and "wasser" as compact
## JSON text in Godot coordinates, each only if the house has any.
static func encode(extras: Dictionary) -> Dictionary:
	var out := {}
	var places: Array = []
	for v: Variant in _list(extras.get(SEATS)):
		var d: Dictionary = v
		var art := maxi(ARTS.find(str(d.get("art", SEAT))), 0)
		var up := float(d["z"])
		if str(d.get("clip", "")) == RECLINE_CLIP:
			art = ARTS.find(RECLINED)
			up = float(d["figur_z"])
		var at := [_cm(d["x"]), _cm(up), _cm(-float(d["y"]))]
		var rec := [art] + at + [_cm(d.get("grad", 0.0)), int(d.get("e", 0))]
		var plays := INSTRUMENTS.find(str(d.get("instrument", "")))
		if plays > 0:
			rec.append(plays)
		places.append(rec)
	if not places.is_empty():
		out["plaetze"] = JSON.stringify(places)
	var pools: Array = []
	for v: Variant in _list(extras.get(WATER)):
		var d: Dictionary = v
		var rim: Array = []
		for p: Array in d["umriss"]:
			rim.append([_cm(p[0]), _cm(-float(p[1]))])
		var heights := [_cm(d["spiegel_z"]), _cm(d["grund_z"])]
		pools.append([str(d.get("art", "becken")), int(d.get("e", 0)), rim] + heights)
	if not pools.is_empty():
		out["wasser"] = JSON.stringify(pools)
	return out


static func decode_seats(text: String) -> Array:
	var out: Array = []
	for p: Array in _list(text):
		var rec := {"art": ARTS[clampi(int(p[0]), 0, ARTS.size() - 1)], "etage": int(p[5])}
		rec["pos"] = Vector3(float(p[1]), float(p[2]), float(p[3]))
		rec["rot"] = float(p[4])
		if p.size() > 6:
			rec["instrument"] = INSTRUMENTS[clampi(int(p[6]), 0, INSTRUMENTS.size() - 1)]
		out.append(rec)
	return out


static func decode_basins(text: String) -> Array:
	var out: Array = []
	for p: Array in _list(text):
		var rim := PackedVector2Array()
		for q: Array in p[2]:
			rim.append(Vector2(float(q[0]), float(q[1])))
		if rim.size() < 3:
			continue
		var rec := {"art": str(p[0]), "etage": int(p[1]), "umriss": rim}
		rec["spiegel"] = float(p[3])
		rec["grund"] = float(p[4])
		out.append(rec)
	return out


static func _list(raw: Variant) -> Array:
	if raw is String and not (raw as String).is_empty():
		raw = JSON.parse_string(raw)
	return raw as Array if raw is Array else []


static func _cm(v: Variant) -> float:
	return snappedf(float(v), 0.01)
