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
	[-1001.5 - 6.0, 201.0, 0.0, MODULE, 17, 90.0],  # container quay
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
	["industrie/portalkran", -989.0, 250.0, 0.0],
	["industrie/portalkran", -989.0, 330.0, 0.0],
	["hafen/hafenkran", -994.0, 214.0, 90.0],
	["hafen/hafenkran", -994.0, 290.0, 90.0],
]
## Container yard: first stack, steps, columns and rows.
const YARD := [-962.0, 214.0, 17.0, 26.0, 4, 6]
const STACK := "industrie/containerstapel"
## The street runs on from the turning circle at the end of the river street.
const FROM := Vector2(-862.0, -300.0)
const WAY: Array[Vector2] = [
	Vector2(-859, -280), Vector2(-859, -255), Vector2(-864, -230), Vector2(-874, -205)
]
const TO := Vector2(-893.5, -175.0)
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
	var street := _street(map)
	print("HAFEN placed=%d street=%s" % [map.buildings_placed.size(), street])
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
	var mine := {}
	for e: Dictionary in list:
		mine[e["key"]] = true
	var kept: Array[Dictionary] = []
	for e: Dictionary in map.buildings_placed:
		if not mine.has(e["key"]):
			kept.append(e)
	map.buildings_placed = kept + list


## Extends the river street to the cruise terminal; its turning circle moves to the new end.
func _street(map: MapData) -> String:
	var start := {}
	var top := 0
	var last := 0
	for n: Dictionary in map.nodes:
		top = maxi(top, int(n["id"]))
		if Vector2(n["x"], n["z"]).distance_to(FROM) < 0.1:
			start = n
		if Vector2(n["x"], n["z"]).distance_to(TO) < 0.1:
			return "already there"
	for s: Dictionary in map.segments:
		last = maxi(last, int(s["id"]))
	var points: Array = []
	for p: Vector2 in WAY:
		points.append([p.x, p.y, 0.0])
	map.nodes.append({"id": float(top + 1), "x": TO.x, "z": TO.y, "y": 0.0})
	map.segments.append(
		{
			"id": float(last + 1),
			"a": start["id"],
			"b": float(top + 1),
			"class": "COLLECTOR",
			"kind": "strasse",
			"name": "Am Kreuzfahrtkai",
			"points": points
		}
	)
	for c: Dictionary in map.cul_de_sacs:
		if Vector2(c["x"], c["z"]).distance_to(FROM) < 0.1:
			c["x"] = TO.x
			c["z"] = TO.y
			c["radius"] = CIRCLE
	return "%d m" % roundi(FROM.distance_to(TO))
