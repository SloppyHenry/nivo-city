class_name HomeDoors
extends RefCounted
## Where the own apartment sits in its building: apartment doors per floor from the
## room layout ([method unit_doors]), the own door per house ([method door_of]) and
## the own elevator of apartments without a hallway ([method add_lift]).

## Rooms on the hallway that belong to nobody's home.
const COMMON: Array[String] = ["flur", "treppenhaus", "lager"]
## The hallway and a room of a unit share a wall: gap (m) and least length (m); a niche of a
## room counts less than its real walls.
const WALL := 0.6
const MIN_WALL := 0.7
const NICHE := 0.5


## Apartment doors on floor [param floor_index]: per unit next to the hallway
## {einheit, pos (local, in the hallway, y 0), rein (direction into the unit)}.
## Taken from the room layout: the unit room with the longest wall on the hallway. The Rust
## side counts the same way (`interior/fassade/einheiten.rs`).
static func unit_doors(m: InteriorModel, floor_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var here := m._rooms.filter(
		func(r: Dictionary) -> bool: return int(r.get("etage", 0)) == floor_index
	)
	var best: Dictionary = {}
	for hall: Dictionary in here:
		if hall.get("typ") != "flur":
			continue
		for r: Dictionary in here:
			var unit := str(r.get("einheit", ""))
			if COMMON.has(str(r.get("typ"))) or unit.is_empty():
				continue
			for across: bool in [false, true]:
				var d := _door_between(hall, r, across)
				if not d.is_empty() and d["len"] > float(best.get(unit, {"len": 0.0})["len"]):
					d["einheit"] = unit
					best[unit] = d
	for unit: String in best:
		out.append(best[unit])
	return out


## Door from [param hall] into room [param r] through their shared wall, {} without one;
## [param across]: a wall at the side of the hallway (left or right), else front or back.
static func _door_between(hall: Dictionary, r: Dictionary, across: bool) -> Dictionary:
	var along := "y" if across else "x"
	var depth := "x" if across else "y"
	var side := 0.0
	if absf(float(r[depth][0]) - float(hall[depth][1])) < WALL:
		side = 1.0
	elif absf(float(r[depth][1]) - float(hall[depth][0])) < WALL:
		side = -1.0
	var lo := maxf(float(r[along][0]), float(hall[along][0]))
	var hi := minf(float(r[along][1]), float(hall[along][1]))
	if side == 0.0 or hi - lo < MIN_WALL:
		return {}
	var mid := (float(hall[depth][0]) + float(hall[depth][1])) * 0.5
	var at := (lo + hi) * 0.5
	# Blender y -> Godot -z (as with the elevators).
	return {
		"len": (hi - lo) * (NICHE if bool(r.get("nische", false)) else 1.0),
		"pos": Vector3(mid, 0.0, -at) if across else Vector3(at, 0.0, -mid),
		"rein": Vector3(side, 0.0, 0.0) if across else Vector3(0.0, 0.0, -side),
		"breite": absf(float(r[along][1]) - float(r[along][0])),
		"tiefe": absf(float(r[depth][1]) - float(r[depth][0])),
		"wand": side * (float(hall[depth][1]) - float(hall[depth][0])) * 0.5,
	}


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
	lift.build({}, -out, 1)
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
