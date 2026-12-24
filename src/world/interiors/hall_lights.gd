class_name HallLights
extends RefCounted
## Light of a cinema: the lamps and lights of each hall go down while its film runs. The root
## extra `saallicht_json` {hall number: {lampen: [index in the furniture list], lichter: [name]}}
## says which; step lights and exit signs stay on. [method plan] and [method lamps] are pure
## data and thread-safe, the rest is main thread only.

const EXTRA := "saallicht_json"
## Field of a light or furniture group that belongs to a hall, and its group of nodes.
const FIELD := "saal"
const GROUP := &"saallicht"
const NAME := "_licht_"
## Lights of a room reach this share of its longer side (m), at least and at most.
const REACH_SHARE := 0.6
const REACH_MIN := 6.0
const REACH_MAX := 20.0
## Energy of a light that reaches [constant REACH_MIN]; it grows faster than the reach, or
## small tiled rooms are blown out.
const ENERGY := 0.4
const GROWTH := 1.6
## The dark walls of a hall swallow a lot.
const HALL_SHARE := 2.4
const GLOW := &"glow_max"
## Seconds from bright to dark.
const FADE := 2.5

static var _looks: Dictionary[int, ShaderMaterial] = {}


## Lights of a cinema: {pos, farbe, energie, weite, saal}; [] for any other house.
## [param lights]: {pos, farbe, name} of the model, [param rooms] its `raeume`.
static func plan(ex: Dictionary, lights: Array[Dictionary], rooms: Array) -> Array[Dictionary]:
	var halls := _table(ex)
	var out: Array[Dictionary] = []
	if halls.is_empty():
		return out
	for l: Dictionary in lights:
		var pos: Vector3 = l["pos"]
		var reach := REACH_MIN
		for r: Dictionary in rooms:
			var box := _box(r)
			if box.has_point(pos):
				reach = maxf(box.size.x, box.size.z) * REACH_SHARE
		reach = clampf(reach, REACH_MIN, REACH_MAX)
		var one := InteriorLights.one(
			pos, l["farbe"], ENERGY * pow(reach / REACH_MIN, GROWTH), reach
		)
		for hall: String in halls:
			for part: String in halls[hall].get("lichter", []):
				if str(l["name"]).ends_with(NAME + part):
					one[FIELD] = int(hall)
					one["energie"] *= HALL_SHARE
		out.append(one)
	return out


## Hall number of each lamp in the furniture list: {index: hall}.
static func lamps(ex: Dictionary) -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	var halls := _table(ex)
	for hall: String in halls:
		for i: float in halls[hall].get("lampen", []):
			out[int(i)] = int(hall)
	return out


## Look of the lamps of hall [param hall] (0 = none: like all furniture).
static func look(hall: int) -> ShaderMaterial:
	if hall == 0:
		return InteriorPiece.material()
	if not _looks.has(hall):
		_looks[hall] = InteriorPiece.material().duplicate() as ShaderMaterial
	return _looks[hall]


## Puts [param light] under the switch of the hall in [param data] ([constant FIELD]).
static func join(light: Light3D, data: Dictionary) -> void:
	var hall := int(data.get(FIELD, 0))
	if hall == 0:
		return
	light.set_meta(GROUP, [hall, light.light_energy])
	light.add_to_group(GROUP)
	light.light_energy *= level(hall)


## How bright hall [param hall] is, 0 to 1.
static func level(hall: int) -> float:
	return float(look(hall).get_shader_parameter(GLOW)) / InteriorLook.NEON_INSIDE


## Sets the light of hall [param hall] to [param share].
static func dim(tree: SceneTree, hall: int, share: float) -> void:
	look(hall).set_shader_parameter(GLOW, InteriorLook.NEON_INSIDE * share)
	for node: Node in tree.get_nodes_in_group(GROUP):
		var own: Array = node.get_meta(GROUP)
		if int(own[0]) == hall:
			(node as Light3D).light_energy = float(own[1]) * share


## Box of a room of the model data (Blender axes) in Godot.
static func _box(room: Dictionary) -> AABB:
	var xs: Array = room["x"]
	var ys: Array = room["y"]
	var from := Vector3(float(xs[0]), float(room["boden_z"]), -float(ys[1]))
	var size := Vector3(float(xs[1]) - from.x, float(room["hoehe_m"]), -float(ys[0]) - from.z)
	return AABB(from, size)


static func _table(ex: Dictionary) -> Dictionary:
	var raw: Variant = ex.get(EXTRA)
	var data: Variant = JSON.parse_string(raw) if raw is String else raw
	return data if data is Dictionary else {}
