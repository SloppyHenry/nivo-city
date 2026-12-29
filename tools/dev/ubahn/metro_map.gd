extends RefCounted
## Small test map of the subway: two parallel main streets with cross streets and some houses,
## three stations, the last one 90 m beside the axis of the others (curves, lane changes).

const NAMES: Array[String] = ["Westtor", "Mitte", "Parkallee"]
const HALLS: Array[Vector2] = [Vector2(-300, 0), Vector2(0, 0), Vector2(330, 90)]
## Without homes, so that every game starts in the street.
const HOUSES: Array[String] = ["laeden/friseur", "laeden/elektronik"]


## The map; trains every [param headway] s.
static func make(headway := 60.0) -> MapData:
	var m := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "U-Bahn-Probe")
	var id := 0
	var xs: Array[float] = [-480.0, -160.0, 160.0, 480.0]
	for z: float in [0.0, 90.0]:
		for x: float in xs:
			m.nodes.append({"id": id, "x": x, "z": z, "y": 0.0})
			id += 1
	for row: int in 2:
		for i: int in 3:
			_street(m, row * 4 + i, row * 4 + i + 1, "MAIN")
	for i: int in 4:
		_street(m, i, i + 4, "COLLECTOR")
	for i: int in 8:
		var at := {"key": HOUSES[i % 2], "x": -390.0 + i * 110.0, "z": -32.0, "rot": 0.0}
		m.buildings_placed.append(at)
	m.player_start = {"x": -345.0, "z": -9.5, "rot": 90.0, "gesetzt": true, "modus": "fuss"}
	m.metro = metro(headway)
	return m


## Saves the map with trains of [param kind] and makes it the one the game loads; returns its
## folder.
static func use(headway := 60.0, kind := "alt") -> String:
	var dir := MapStore.user_dir("ubahn_probe")
	var map := make(headway)
	map.metro["linien"][0]["zug"] = kind
	if not MapStore.save_map(map, dir):
		push_error("; ".join(MapStore.last_errors))
		return ""
	MapSource.active_dir = dir
	MapSource.reset()
	return dir


static func metro(headway: float) -> Dictionary:
	var edit: RefCounted = ClassDB.instantiate(&"MetroNative")
	edit.call(&"set_map", surroundings([0.0, 90.0], 480.0))
	for p: Vector2 in HALLS:
		edit.call(&"hall_to", p, 8.0, 64.0, 0.0, true, false)
		edit.call(&"hall_click")
	var d: Dictionary = JSON.parse_string(edit.call(&"map_json", "{}") as String)
	var stops := []
	for i: int in (d["bahnhoefe"] as Array).size():
		var s: Dictionary = d["bahnhoefe"][i]
		s["name"] = NAMES[i]
		s["wand"] = ["fliesen", "beton", "glas"][i]
		stops.append(int(s["id"]))
	(d["bahnhoefe"][1] as Dictionary)["aufgaenge"] = [
		{"platz": "a", "art": "treppe"}, {"platz": "d", "art": "treppe"}
	]
	var line := {"id": 1, "name": "U1", "farbe": "22e7ff", "halte": stops, "takt": headway}
	d["linien"] = [line.merged({"wagen": 3, "zug": "alt"})]
	return d


## What the subway knows of the map: main streets along x at every z of [param rows].
static func surroundings(rows: Array[float], half: float) -> Dictionary:
	var roads: Array[PackedVector3Array] = []
	var info := PackedFloat32Array()
	for z: float in rows:
		roads.append(PackedVector3Array([Vector3(-half, 0, z), Vector3(half, 0, z)]))
		info.append_array([8.0, 16.0, 0.0, 1.0, 1.0])
	return {"roads": roads, "road_info": info}


static func _street(m: MapData, a: int, b: int, cls: String) -> void:
	var s := {"id": m.segments.size(), "a": a, "b": b, "class": cls, "kind": "strasse"}
	m.segments.append(s.merged({"name": "Straße %d" % m.segments.size(), "points": []}))
