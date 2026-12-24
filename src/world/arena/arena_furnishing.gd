class_name ArenaFurnishing
extends RefCounted
## Sorts the furniture list of the arena ([HouseList]): the seats of the stands
## ([ArenaSeats]), what stands on the forecourt, the trusses the light show can lower, and
## everything else in the house. Nothing of it is in the model itself.

const SEAT := "arena_sitz"
## The lanes at the entrance (Blender y): shown with the forecourt, not with the house.
const FORECOURT_Y := 70.0
## Behind the stage (Blender y).
const BACKSTAGE_Y := -38.5
const BACKSTAGE := "Backstage"
## Parts of a truss that comes down, and how close to its lamps they hang (m).
const TRUSS: Array[String] = ["technik_traverse_", "technik_kettenzug"]
const TRUSS_GAP := 0.05
const LAMPS := "technik_json"

## Groups of [method HouseList.read].
var seats: Array[Dictionary] = []
var forecourt: Array[Dictionary] = []
## Everything else by area: backstage and each floor in front of it. [HouseFurniture] lights a
## limited number of lamps at a time, too few for the whole arena in one go.
var house: Dictionary[String, Array] = {}
## Trusses that come down, by the name of their row: {"hub" (m), "teile" (groups)}.
var trusses: Dictionary[String, Dictionary] = {}


static func of(extras: Dictionary) -> ArenaFurnishing:
	var out := ArenaFurnishing.new()
	var data := _dict(extras.get(HouseList.EXTRA, ""))
	var names: Array = data.get("teile", [])
	var rows := lifts(extras)
	var sorted := {"sitze": [], "vorplatz": []}
	for o: Array in data.get("orte", []):
		var bin := _bin(str(names[int(o[0])]), o, rows)
		if not sorted.has(bin):
			sorted[bin] = []
		sorted[bin].append(o)
	out.seats = _groups(names, sorted["sitze"])
	out.forecourt = _groups(names, sorted["vorplatz"])
	for bin: String in sorted:
		if rows.has(bin):
			out.trusses[bin] = {"hub": rows[bin].x, "teile": _groups(names, sorted[bin])}
		elif bin not in ["sitze", "vorplatz"]:
			out.house[bin] = _groups(names, sorted[bin])
	return out


## Rows of lamps that come down: how far and where (Blender y), {row: Vector2}.
static func lifts(extras: Dictionary) -> Dictionary[String, Vector2]:
	var out: Dictionary[String, Vector2] = {}
	for lamp: Dictionary in _dict(extras.get(LAMPS, "")).get("lampen", []):
		var hub: Variant = lamp.get("hub_m")
		if hub == null:
			continue
		var at := Vector2(float(hub), float(lamp["pos"][1]))
		# Blinders and strobes hang on the same truss in rows of their own.
		if not out.values().has(at):
			out[str(lamp["reihe"])] = at
	return out


static func _bin(part: String, o: Array, rows: Dictionary[String, Vector2]) -> String:
	if part.begins_with(SEAT):
		return "sitze"
	if float(o[3]) > FORECOURT_Y:
		return "vorplatz"
	if (
		is_zero_approx(float(o[5]))
		and TRUSS.any(func(t: String) -> bool: return part.begins_with(t))
	):
		for row: String in rows:
			if absf(rows[row].y - float(o[3])) < TRUSS_GAP:
				return row
	return BACKSTAGE if float(o[3]) < BACKSTAGE_Y else "Ebene_%d" % int(o[1])


static func _groups(names: Array, places: Array) -> Array[Dictionary]:
	return HouseList.read({HouseList.EXTRA: {"teile": names, "orte": places}})


static func _dict(raw: Variant) -> Dictionary:
	var data: Variant = JSON.parse_string(raw) if raw is String and not raw.is_empty() else raw
	return data as Dictionary if data is Dictionary else {}
