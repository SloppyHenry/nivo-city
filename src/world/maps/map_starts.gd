class_name MapStarts
extends RefCounted
## Player starts of a map: the main start [member MapData.player_start] (key `spieler_start`,
## as in every older map) plus further starts [member MapData.starts] (key `starts`). Every
## start has a view direction `rot` (degrees), a mode `modus` (`fuss` / `auto`) and an
## optional `name`. Old maps with one start load unchanged; their mode is `auto`.

const MODES: Array[String] = ["auto", "fuss"]
const MODE_LABELS := {"auto": "Auto", "fuss": "zu Fuß"}
const MAX_STARTS := 64


## All starts, main start first: [{x, z, rot, modus, name, haupt}].
static func all(map: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if map == null:
		return out
	out.append(_norm(map.player_start, true))
	for s: Dictionary in map.starts:
		out.append(_norm(s, false))
	return out


static func _norm(s: Dictionary, main: bool) -> Dictionary:
	var mode := str(s.get("modus", "auto"))
	return {
		"x": float(s.get("x", 0.0)),
		"z": float(s.get("z", 0.0)),
		"rot": float(s.get("rot", 0.0)),
		"modus": mode if mode in MODES else "auto",
		"name": str(s.get("name", "")),
		"haupt": main,
	}


## A start entry (JSON-safe). Mode `auto` and an empty name are left out, so a single start
## stays in the old format.
static func entry(p: Vector2, rot: float, mode: String = "auto", name: String = "") -> Dictionary:
	var d := {"x": snappedf(p.x, 0.01), "z": snappedf(p.y, 0.01), "rot": snappedf(rot, 0.01)}
	if mode != "auto":
		d["modus"] = mode
	if not name.is_empty():
		d["name"] = name
	return d


## Adds a further start; false at [constant MAX_STARTS].
static func add(map: MapData, s: Dictionary) -> bool:
	if map.starts.size() + 1 >= MAX_STARTS:
		return false
	map.starts.append(s)
	return true


## Removes start [param i] (index in [method all]); removing the main start promotes the next.
static func remove(map: MapData, i: int) -> bool:
	if i <= 0:
		if map.starts.is_empty():
			return false
		make_main(map, 1)
		map.starts.remove_at(0)
		return true
	if i - 1 >= map.starts.size():
		return false
	map.starts.remove_at(i - 1)
	return true


## Makes start [param i] (index in [method all]) the main start; the old one becomes a further one.
static func make_main(map: MapData, i: int) -> void:
	if i <= 0 or i - 1 >= map.starts.size():
		return
	var old := map.player_start.duplicate(true)
	old.erase("gesetzt")
	var new_main := map.starts[i - 1].duplicate(true)
	new_main["gesetzt"] = true
	map.player_start = new_main
	map.starts[i - 1] = old


## Writes [param s] (fields of [method all]) back as start [param i].
static func set_at(map: MapData, i: int, s: Dictionary) -> void:
	var at := Vector2(float(s["x"]), float(s["z"]))
	var d := entry(at, float(s["rot"]), str(s.get("modus", "auto")), str(s.get("name", "")))
	if i <= 0:
		d["gesetzt"] = true
		map.player_start = d
	elif i - 1 < map.starts.size():
		map.starts[i - 1] = d


## Index (in [method all]) of the start nearest to [param p] within [param reach] m, -1.
static func index_near(map: MapData, p: Vector2, reach: float) -> int:
	var best := -1
	var best_d := reach
	var list := all(map)
	for i: int in list.size():
		if i == 0 and not bool(map.player_start.get("gesetzt", false)) and map.starts.is_empty():
			continue
		var d := Vector2(float(list[i]["x"]), float(list[i]["z"])).distance_to(p)
		if d <= best_d:
			best = i
			best_d = d
	return best
