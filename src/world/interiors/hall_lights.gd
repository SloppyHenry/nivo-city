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
## Glow of the lamps of a hall: they are large and close above the upper rows.
const LAMP_GLOW := 0.4
## Seconds from bright to dark.
const FADE := 2.5
## Seconds until the lights of a hall one enters are up.
const ENTER := 0.6

static var _looks: Dictionary[int, ShaderMaterial] = {}
## How far the lights of each hall are up as the player is there. They cast no shadows and would
## shine through the walls into the rooms next door; 0 = all rooms that are no hall.
static var _near: Dictionary[int, float] = {0: 1.0}


## Lights of a cinema: {pos, farbe, energie, weite, saal}; [] for any other house.
## [param lights]: {pos, farbe, name} of the model, [param rooms] its `raeume`.
static func plan(ex: Dictionary, lights: Array[Dictionary], rooms: Array) -> Array[Dictionary]:
	var halls := _table(ex)
	var out: Array[Dictionary] = []
	if halls.is_empty():
		return out
	for l: Dictionary in lights:
		var pos: Vector3 = l["pos"]
		var reach := _reach(pos, rooms)
		var one := InteriorLights.one(
			pos, l["farbe"], ENERGY * pow(reach / REACH_MIN, GROWTH), reach
		)
		one[FIELD] = 0
		for hall: String in halls:
			for part: String in halls[hall].get("lichter", []):
				if str(l["name"]).ends_with(NAME + part):
					one[FIELD] = int(hall)
					one["energie"] *= HALL_SHARE
		out.append(one)
	return out


## Reach of a light at [param pos]: by the smallest room around it, as the box of a hall also
## holds the rooms below its rows.
static func _reach(pos: Vector3, rooms: Array) -> float:
	var side := INF
	for r: Dictionary in rooms:
		var box := _box(r)
		if box.has_point(pos):
			side = minf(side, maxf(box.size.x, box.size.z))
	return REACH_MIN if is_inf(side) else clampf(side * REACH_SHARE, REACH_MIN, REACH_MAX)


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
		var own := InteriorPiece.material().duplicate() as ShaderMaterial
		own.set_shader_parameter(GLOW, LAMP_GLOW)
		_looks[hall] = own
	return _looks[hall]


## Puts [param light] under the switch of the hall in [param data], if it has a [constant FIELD].
static func join(light: Light3D, data: Dictionary) -> void:
	if not data.has(FIELD):
		return
	var hall := int(data[FIELD])
	light.set_meta(GROUP, [hall, light.light_energy])
	light.add_to_group(GROUP)
	light.light_energy *= level(hall) * near(hall)


## How far the lights of hall [param hall] are up as the player is there, 0 to 1.
static func near(hall: int) -> float:
	return _near.get(hall, 0.0)


## The player is in hall [param hall] now (0 = in none); call every frame.
static func follow(tree: SceneTree, hall: int, delta: float) -> void:
	_near[hall] = near(hall)
	for other: int in _near:
		var wanted := 1.0 if other == hall else 0.0
		if _near[other] != wanted:
			_near[other] = move_toward(_near[other], wanted, delta / ENTER)
			_shine(tree, other)


## How bright hall [param hall] is, 0 to 1.
static func level(hall: int) -> float:
	if hall == 0:
		return 1.0
	return float(look(hall).get_shader_parameter(GLOW)) / LAMP_GLOW


## Sets the light of hall [param hall] to [param share].
static func dim(tree: SceneTree, hall: int, share: float) -> void:
	look(hall).set_shader_parameter(GLOW, LAMP_GLOW * share)
	_shine(tree, hall)


static func _shine(tree: SceneTree, hall: int) -> void:
	var share := level(hall) * near(hall)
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
