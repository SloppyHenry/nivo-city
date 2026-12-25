extends SceneTree
## Puts the harbour of Neontal onto the map: quay modules along the basins, cruise and ferry
## terminal, lighthouse, water rescue, cranes and containers, and the street to the cruise
## terminal. Earlier entries of the same models are replaced, everything else stays.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/hafen_bauten.gd [von=<map folder>] [nach=<map folder>]

const KAI := "hafen/harbor_mod_kai_12m"
const PIER := "hafen/harbor_mod_pier_12m"
const MODULE := 12.0
## Row of quay modules: middle of the first one, step to the next (x, z), count, direction.
const ROWS := [
	[-1001.5 - 6.0, 201.0, 0.0, MODULE, 14, 90.0],  # container quay, up to the turning circle
	[-966.0, 115.0, MODULE, 0.0, 2, 0.0],  # south of the basin, west of the water rescue
	[-918.0, 115.0, MODULE, 0.0, 9, 0.0],
	[-810.0, -3.0, 0.0, MODULE, 10, 90.0],  # east of the basin
	[-816.0, -50.0, -MODULE, 0.0, 12, 180.0],  # north of the basin
	[-972.0, 42.0, 0.0, MODULE, 6, 270.0],  # land tongue
]
## Middle of the cruise quay and the angle of its land side.
const CRUISE_AT := Vector2(-932.4, -189.0)
const CRUISE_TURN := 68.59
const HOUSES := [
	[HarbourModels.FERRY, -810.0, -29.0, 90.0],
	[HarbourModels.LIGHTHOUSE, -975.0, -59.0, -90.0],
	[HarbourModels.RESCUE, -936.0, 131.5, 180.0],
	[HarbourModels.MARINA, -827.5, 58.0, 90.0],
	["industrie/portalkran", -989.0, 250.0, 0.0],
	["industrie/portalkran", -989.0, 330.0, 0.0],
	["hafen/hafenkran", -994.0, 214.0, 90.0],
	["hafen/hafenkran", -994.0, 290.0, 90.0],
]
## Ships and boats: key, x, z, turn (0 = bow to the north).
const SHIPS := [
	["fahrzeuge/ship_cruise_club", -943.3, -193.3, -21.41],
	["fahrzeuge/ship_container", -1014.8, 236.0, 0.0],
	["fahrzeuge/ship_oil_tanker", -1014.8, 312.0, 0.0],
	["fahrzeuge/ship_tugboat", -1012.8, 364.0, 180.0],
	["fahrzeuge/ship_car_ferry", -842.4, -39.0, -90.0],
	["fahrzeuge/ship_passenger_ferry", -890.0, -45.4, 90.0],
	["fahrzeuge/boat_motor_yacht", -866.0, 111.4, 90.0],
	["fahrzeuge/boat_police_patrol", -935.6, 107.0, 0.0],
	["fahrzeuge/boat_fireboat", -943.4, 107.0, 0.0],
	["fahrzeuge/boat_sailboat", -837.5, 43.95, 90.0],
	["fahrzeuge/boat_fishing_small", -837.5, 50.55, 90.0],
	["fahrzeuge/boat_sailboat", -837.5, 59.45, 90.0],
]
## Boats to take the helm of: name, x, z, direction.
const BERTHS := [
	["Hafenbecken Süd", -900.0, 112.7, 90.0],
	["Hafenbecken Nord", -925.0, -47.7, 90.0],
	["Landzunge", -969.7, 75.0, 0.0],
]
## The river ends here in the hillside ([constant HarbourSights.PORTAL]).
const PORTAL_AT := Vector2(-1045.0, 403.2)
## Container yard: first stack, steps, columns and rows.
const YARD := [-962.0, 214.0, 17.0, 26.0, 4, 6]
const STACK := "industrie/containerstapel"
## Streets: name, class, points; each ends in a turning circle. The first one runs on from the
## end of the river street, whose circle moves along, the second one meets the crane pier.
const STREETS := [
	[
		"Am Kreuzfahrtkai",
		"COLLECTOR",
		[[-862, -300], [-859, -280], [-859, -255], [-864, -230], [-874, -205], [-893.5, -175]]
	],
	[
		"Am Fähranleger",
		"LANE",
		[[-772, -83.05], [-772, -40], [-774, -15], [-778, 4], [-780, 30], [-783, 62]]
	],
]
const CIRCLE := 11.0


func _initialize() -> void:
	var from := "res://resources/karten/neontal"
	var to := from
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("von="):
			from = a.trim_prefix("von=")
		elif a.begins_with("nach="):
			to = a.trim_prefix("nach=")
	var map := MapStore.load_map(from)
	if map == null:
		printerr("hafen_bauten.gd: ", MapStore.last_errors)
		quit(1)
		return
	_place(map)
	_moor(map)
	for s: Array in STREETS:
		_street(map, s[0], s[1], s[2])
	print("HAFEN placed=%d streets=%d" % [map.buildings_placed.size(), map.segments.size()])
	print("HAFEN ", "written" if _save(map, to) else "failed")
	quit()


## Like [method MapStore.save_map], but without an empty list of stops (the shipped map has none).
static func _save(map: MapData, dir: String) -> bool:
	var doc: Dictionary = JSON.parse_string(MapStore.to_text(map))
	if map.stops.is_empty():
		doc.erase("haltepunkte")
	return MapStore.save_text(JSON.stringify(doc, "\t", false), dir)


static func _entry(key: String, x: float, z: float, rot: float) -> Dictionary:
	return {"key": key, "x": snappedf(x, 0.01), "z": snappedf(z, 0.01), "rot": rot}


func _place(map: MapData) -> void:
	var list: Array[Dictionary] = []
	for r: Array in ROWS:
		for i: int in int(r[4]):
			list.append(_entry(KAI, r[0] + r[2] * i, r[1] + r[3] * i, r[5]))
	list.append(_entry(HarbourModels.CRUISE, CRUISE_AT.x, CRUISE_AT.y, CRUISE_TURN))
	var along := Vector2(cos(deg_to_rad(CRUISE_TURN)), -sin(deg_to_rad(CRUISE_TURN)))
	for off: float in [-41.0, -29.0, 29.0, 41.0]:
		var at := CRUISE_AT + along * off
		list.append(_entry(PIER, at.x, at.y, CRUISE_TURN))
	for h: Array in HOUSES:
		list.append(_entry(h[0], h[1], h[2], h[3]))
	for i: int in int(YARD[4]) * int(YARD[5]):
		var x: float = YARD[0] + YARD[2] * (i % int(YARD[4]))
		var z: float = YARD[1] + YARD[3] * (i / int(YARD[4]))
		list.append(_entry(STACK, x, z, 180.0 if i % 3 == 1 else 0.0))
	for s: Array in SHIPS:
		list.append(_entry(s[0], s[1], s[2], s[3]))
	var mine := {}
	for e: Dictionary in list:
		mine[e["key"]] = true
	var kept: Array[Dictionary] = []
	for e: Dictionary in map.buildings_placed:
		if not mine.has(e["key"]):
			kept.append(e)
	map.buildings_placed = kept + list


## Berths and the portal at the end of the river.
func _moor(map: MapData) -> void:
	var names := {}
	for p: Dictionary in map.places:
		names[str(p.get("name", ""))] = true
	for b: Array in BERTHS:
		if not names.has(b[0]):
			map.places.append(
				{"art": MapPlaces.BERTH, "name": b[0], "x": b[1], "z": b[2], "richtung": b[3]}
			)
	var portal := func(p: Dictionary) -> bool: return str(p["typ"]) == HarbourSights.PORTAL
	if not map.props.any(portal):
		map.props.append(
			{"typ": HarbourSights.PORTAL, "x": PORTAL_AT.x, "z": PORTAL_AT.y, "rot": 180.0}
		)


## Adds a street through [param way] unless one of that name is there.
func _street(map: MapData, name: String, cls: String, way: Array) -> void:
	var last := 0
	for s: Dictionary in map.segments:
		last = maxi(last, int(s["id"]))
		if str(s["name"]) == name:
			return
	var a := Vector2(way[0][0], way[0][1])
	var b := Vector2(way[-1][0], way[-1][1])
	var points: Array = []
	for p: Array in way.slice(1, -1):
		points.append([float(p[0]), float(p[1]), 0.0])
	map.segments.append(
		{
			"id": float(last + 1),
			"a": _node(map, a),
			"b": _node(map, b),
			"class": cls,
			"kind": "strasse",
			"name": name,
			"points": points
		}
	)
	for c: Dictionary in map.cul_de_sacs:
		if Vector2(c["x"], c["z"]).distance_to(a) < 0.1:
			c["x"] = b.x
			c["z"] = b.y
			return
	map.cul_de_sacs.append({"x": b.x, "z": b.y, "radius": CIRCLE})


## Id of the node at [param at], a new one if there is none.
func _node(map: MapData, at: Vector2) -> float:
	var top := 0
	for n: Dictionary in map.nodes:
		top = maxi(top, int(n["id"]))
		if Vector2(n["x"], n["z"]).distance_to(at) < 0.1:
			return float(n["id"])
	map.nodes.append({"id": float(top + 1), "x": at.x, "z": at.y, "y": 0.0})
	return float(top + 1)
