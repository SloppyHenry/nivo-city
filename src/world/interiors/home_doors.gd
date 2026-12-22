class_name HomeDoors
extends RefCounted
## Where the own apartment sits in its building: apartment doors per floor from the
## room layout ([method unit_doors]), the own door per house ([method door_of]) and
## the own elevator of apartments without a hallway ([method add_lift]).


## Apartment doors on floor [param floor_index]: per unit next to the hallway
## {einheit, pos (local, in the hallway, y 0), rein (direction into the unit)}.
## Taken from the room layout: the unit room with the longest wall on the hallway.
static func unit_doors(m: InteriorModel, floor_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var halls := m._rooms.filter(
		func(r: Dictionary) -> bool:
			return int(r.get("etage", 0)) == floor_index and r.get("typ") == "flur"
	)
	var best: Dictionary = {}
	for hall: Dictionary in halls:
		var hy: Array = hall["y"]
		var hx: Array = hall["x"]
		for r: Dictionary in m._rooms:
			var unit := str(r.get("einheit", ""))
			if int(r.get("etage", 0)) != floor_index or r.get("typ") == "flur" or unit.is_empty():
				continue
			var ry: Array = r["y"]
			var rx: Array = r["x"]
			var side := 0.0
			if absf(float(ry[0]) - float(hy[1])) < 0.6:
				side = 1.0
			elif absf(float(ry[1]) - float(hy[0])) < 0.6:
				side = -1.0
			var lo := maxf(float(rx[0]), float(hx[0]))
			var hi := minf(float(rx[1]), float(hx[1]))
			if side == 0.0 or hi - lo < 1.0:
				continue
			if best.has(unit) and float(best[unit]["len"]) >= hi - lo:
				continue
			var mid_y := (float(hy[0]) + float(hy[1])) * 0.5
			# Blender y -> Godot -z (as with the elevators).
			best[unit] = {
				"einheit": unit,
				"len": hi - lo,
				"pos": Vector3((lo + hi) * 0.5, 0.0, -mid_y),
				"rein": Vector3(0.0, 0.0, -side),
				"breite": absf(float(rx[1]) - float(rx[0])),
				"tiefe": absf(float(ry[1]) - float(ry[0])),
			}
	for unit: String in best:
		out.append(best[unit])
	return out


## The own apartment door in building [r] ([house_id] "group/model@x,z"): always
## the same floor and unit per house. {stock, pos (local, hallway), rein}; {} without units.
static func door_of(r: InteriorRoom, house_id: String) -> Dictionary:
	if r == null or r.model == null or r.floors() < 2:
		return {}
	var h := absi(hash(house_id))
	var upper := r.floors() - 1
	for step: int in upper:
		var stock := 1 + (h + step) % upper
		var doors := FlatDoors.of(r.model, stock)
		if doors.is_empty():
			continue
		var d: Dictionary = doors[(h / upper) % doors.size()].duplicate()
		d["stock"] = stock
		return d
	return {}


## The closed entrance door of apartment [r], seen from inside; it also blocks the opening.
static func add_leaf(r: InteriorRoom) -> void:
	var into := -r.door_outward()
	var at := r.door_point() + into * 0.1
	at.y = 0.0  # apartment models have their floor at the origin, unlike buildings
	var leaf := FlatDoors.home_leaf(at, into)
	leaf.name = "Wohnungstuer"
	r.add_child(leaf)


## The apartment's own elevator: a cabin in the door opening, doors facing the room.
static func add_lift(r: InteriorRoom) -> void:
	var lift := InteriorLift.new()
	lift.name = "EigenerAufzug"
	var out := r.door_outward()
	lift.build(null, null, -out, 1)
	lift.position = r.door_point() + out * InteriorLift.FRONT
	lift.position.y = r.floor_y(0) - 0.05
	r.add_child(lift)


## Key W in the elevator of [site]: own elevator or no apartment floors: straight
## into the apartment; else ride to the floor of the own door. True = close the keypad.
static func home_key(
	home: InteriorHome, streamer: InteriorStreamer, site: int, lift: int, body: Node3D, id: String
) -> bool:
	var d := door_of(streamer.room_of(site), id)
	if d.is_empty() or home.is_direct(id):
		home.go_home(body, {"site": site, "lift": lift}, id)
		return true
	if streamer.room_of(site).current_floor == int(d["stock"]):
		return true  # already there: no ride, no arrival
	streamer.ride_lift(site, lift, int(d["stock"]), body)
	return false
