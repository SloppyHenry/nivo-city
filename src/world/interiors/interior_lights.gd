class_name InteriorLights
extends RefCounted
## Light list of an interior floor: {pos, farbe, energie, weite} per light. Thread-safe, pure
## data; [InteriorRoom] makes the lights.

const MAX_LIGHTS := 8
## GLB lights carry Blender watts (energy ~3000, range 4096 m): color stays, strength is normalized.
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 6.0
## Fill light per room, so unlit corners aren't black.
const FILL_ENERGY := 0.4
const FILL_RANGE := 7.0
## Fill lights of a whole house with stairs.
const MAX_FILL := 20


## The model's own [param lights] between heights [param y0] and [param y1].
static func own(lights: Array[Dictionary], y0: float, y1: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in lights:
		var y := (l["pos"] as Vector3).y
		if y >= y0 and y <= y1 and out.size() < MAX_LIGHTS:
			var energy := float(l.get("energie", LIGHT_ENERGY))
			out.append(one(l["pos"], l["farbe"], energy, float(l.get("weite", LIGHT_RANGE))))
	return out


## A fill light per room of [param rooms]; [param level] -1 = rooms of all levels.
static func fill(rooms: Array, level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Variant in _halls_first(rooms):
		var room := r as Dictionary
		if (level >= 0 and int(room.get("etage", 0)) != level) or out.size() >= MAX_FILL:
			continue
		var up := Vector3(0, float(room.get("boden_z", 0.25)) + 2.0, 0)
		out.append(one(room_center(room) + up, NeonPalette.LAMP_WARM, FILL_ENERGY, FILL_RANGE))
	return out


static func one(pos: Vector3, color: Color, energy: float, reach: float) -> Dictionary:
	return {"pos": pos, "farbe": color, "energie": energy, "weite": reach}


## Middle of a room of the model data (Blender x/y) in Godot, at height 0.
static func room_center(room: Dictionary) -> Vector3:
	var xs: Array = room.get("x", [0.0, 0.0])
	var ys: Array = room.get("y", [0.0, 0.0])
	return Vector3((float(xs[0]) + float(xs[1])) * 0.5, 0.0, -(float(ys[0]) + float(ys[1])) * 0.5)


## Halls first, so every level of a stair house gets a light.
static func _halls_first(rooms: Array) -> Array:
	var halls := rooms.filter(func(r: Dictionary) -> bool: return r.get("typ") == "flur")
	return halls + rooms.filter(func(r: Dictionary) -> bool: return r.get("typ") != "flur")
