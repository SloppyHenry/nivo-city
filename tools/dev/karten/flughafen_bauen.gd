extends SceneTree
## Puts the airport of Neontal onto the map: level ground that runs out softly into the hills,
## runway, taxiway and apron from modules, the buildings, the fence and the street to them. Can be
## repeated: earlier entries of the same models are replaced, everything else stays; the ground
## stays as it is once it is level.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/flughafen_bauen.gd [von=<map folder>] [nach=<map folder>]

const Site := preload("res://tools/dev/karten/flughafen_plan.gd")
const Ground := preload("res://tools/dev/karten/flughafen_boden.gd")
const STREET := "Flughafenstraße"
const CIRCLE := 11.0
## Entries of the same models this far from the level ground (m) are not the airport's.
const NEAR := 40.0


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
		printerr("flughafen_bauen.gd: ", MapStore.last_errors)
		quit(1)
		return
	var field := TerrainCodec.decode(map.terrain)
	print("FLUGHAFEN ", Ground.level(field, _lines(map)))
	map.terrain = TerrainCodec.encode(field)
	_place(map)
	_street(map)
	_areas(map)
	print("FLUGHAFEN placed=%d streets=%d" % [map.buildings_placed.size(), map.segments.size()])
	print("FLUGHAFEN ", "written" if _save(map, to) else "failed")
	quit()


## Like [method MapStore.save_map], but without an empty list of stops (the shipped map has none).
static func _save(map: MapData, dir: String) -> bool:
	var doc: Dictionary = JSON.parse_string(MapStore.to_text(map))
	if map.stops.is_empty():
		doc.erase("haltepunkte")
	return MapStore.save_text(JSON.stringify(doc, "\t", false), dir)


func _place(map: MapData) -> void:
	var list := Site.entries()
	var mine := {}
	for e: Dictionary in list:
		mine[e["key"]] = true
	var kept: Array[Dictionary] = []
	for e: Dictionary in map.buildings_placed:
		if not mine.has(e["key"]) or Site.distance(Vector2(e["x"], e["z"])) > NEAR:
			kept.append(e)
	map.buildings_placed = kept + list


## Lines of all streets but the airport's own one, for the ground beside them.
static func _lines(map: MapData) -> Array[PackedVector2Array]:
	var at := {}
	for n: Dictionary in map.nodes:
		at[int(n["id"])] = Vector2(n["x"], n["z"])
	var out: Array[PackedVector2Array] = []
	for s: Dictionary in map.segments:
		if str(s["name"]) == STREET:
			continue
		var line := PackedVector2Array([at[int(s["a"])]])
		for p: Array in s["points"]:
			line.append(Vector2(p[0], p[1]))
		line.append(at[int(s["b"])])
		out.append(line)
	return out


## Runs on from the end of the Schrotthof, whose turning circle moves along.
func _street(map: MapData) -> void:
	var last := 0
	for s: Dictionary in map.segments:
		last = maxi(last, int(s["id"]))
		if str(s["name"]) == STREET:
			return
	var way := Site.street()
	var a := way[0]
	var b := way[way.size() - 1]
	var points: Array = []
	for p: Vector2 in way.slice(1, -1):
		points.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), 0.0])
	var row := {"id": float(last + 1), "a": _node(map, a), "b": _node(map, b)}
	row.merge({"class": "COLLECTOR", "kind": "strasse", "name": STREET, "points": points})
	map.segments.append(row)
	for c: Dictionary in map.cul_de_sacs:
		if Vector2(c["x"], c["z"]).distance_to(a) < 0.1:
			c["x"] = b.x
			c["z"] = b.y
			return
	map.cul_de_sacs.append({"x": b.x, "z": b.y, "radius": CIRCLE})


## Names of the ground, before those of the districts around it. The new street closes a wide block
## south of the freight yard: under its own name it stays open country instead of being built up,
## and the houses of all other blocks stay where they are.
func _areas(map: MapData) -> void:
	var own := {}
	var list: Array[Dictionary] = []
	for a: Dictionary in Site.areas():
		own[a["name"]] = true
		list.append(a)
	for a: Dictionary in map.areas:
		if not own.has(a["name"]):
			list.append(a)
	map.areas = list


## Id of the node at [param at], a new one if there is none.
func _node(map: MapData, at: Vector2) -> float:
	var top := 0
	for n: Dictionary in map.nodes:
		top = maxi(top, int(n["id"]))
		if Vector2(n["x"], n["z"]).distance_to(at) < 0.1:
			return float(n["id"])
	map.nodes.append({"id": float(top + 1), "x": at.x, "z": at.y, "y": 0.0})
	return float(top + 1)
