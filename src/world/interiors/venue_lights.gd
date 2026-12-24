class_name VenueLights
extends RefCounted
## Light of the night life rooms, planned from the data inside the model (rooms, counters,
## stage, dance floor), so it follows when a house is rebuilt. Clubs get colored neon at
## walls, counter, stage and dance floor; large pubs get more warm lamps. No shadows.
## [method plan] and [method tubes] are pure data and thread-safe.

## Field of the model data: {"innen": [{art, x, y, z, breite, laenge …}]}, Blender axes.
const FIELD := "nachtleben_json"
const CLUB := "club"
## A pub whose guest room is larger than this (m²) is dark with one lamp.
const LARGE_M2 := 100.0
const LAMP_STEP := 5.5
const LAMP_ENERGY := 0.7
const LAMP_REACH := 6.5
## Soft white over the whole hall of a club, so ways and faces show between the neon.
const BASE_STEP := 11.0
const BASE_ENERGY := 2.6
const BASE_REACH := 11.0
## Area (m²) of a hall that gets the energies below as they are; smaller ones get less.
const FULL_AREA := 480.0
## Pink weighs heavier than the other colors: on brick and wood it turns red.
const PINK_SHARE := 0.6
## Neon along the walls: one light and one tube per this many meters.
const WALL_STEP := 10.5
const WALL_ENERGY := 2.4
const WALL_REACH := 8.5
const WALL_Y := 2.8
const TUBE_Y := 3.6
const TUBE_SIZE := 0.07
const COUNTER_STEP := 5.0
const COUNTER_ENERGY := 2.0
const STAGE_ENERGY := 4.0
const FLOOR_ENERGY := 2.4
const REACH := 6.5
const WALL_COLORS: Array[Color] = [
	NeonPalette.NEON_CYAN, NeonPalette.NEON_VIOLET, NeonPalette.NEON_YELLOW, NeonPalette.NEON_PINK
]

static var _tube_materials: Dictionary[Color, StandardMaterial3D] = {}


## Lights of a house with the model data [param ex] and its [param rooms]; [] if it is no
## night life house or small enough for its own lamps.
static func plan(ex: Dictionary, rooms: Array) -> Array[Dictionary]:
	var hall := hall_box(ex, rooms)
	if hall.size == Vector3.ZERO:
		return []
	if str(ex.get("nutzung", "")) != CLUB:
		if hall.size.x * hall.size.z <= LARGE_M2:
			return []
		return _grid(hall, LAMP_STEP, NeonPalette.LAMP_WARM, LAMP_ENERGY, LAMP_REACH)
	var out := _grid(hall, BASE_STEP, NeonPalette.LAMP_SOFT, BASE_ENERGY, BASE_REACH)
	for w: Dictionary in _walls(hall):
		var pos: Vector3 = w["pos"] + w["innen"] * 1.2 + Vector3(0, WALL_Y, 0)
		out.append(InteriorLights.one(pos, w["farbe"], WALL_ENERGY, WALL_REACH))
	for spot: Dictionary in _spots(ex):
		out.append_array(_spot_lights(spot, hall))
	var share := clampf(hall.size.x * hall.size.z / FULL_AREA, 0.35, 1.0)
	for l: Dictionary in out:
		l["energie"] *= share * (PINK_SHARE if l["farbe"] == NeonPalette.NEON_PINK else 1.0)
	return out


## Neon tubes on the walls of a club: {box, farbe}; [] elsewhere.
static func tubes(ex: Dictionary, rooms: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hall := hall_box(ex, rooms)
	if hall.size == Vector3.ZERO or str(ex.get("nutzung", "")) != CLUB:
		return out
	var y := minf(TUBE_Y, hall.size.y - 0.9)
	for w: Dictionary in _walls(hall):
		var along := (w["innen"] as Vector3).cross(Vector3.UP).abs()
		var size := along * float(w["schritt"]) * 0.7 + (Vector3.ONE - along) * TUBE_SIZE
		var mid: Vector3 = w["pos"] + w["innen"] * 0.1 + Vector3(0, y, 0)
		out.append({"box": AABB(mid - size * 0.5, size), "farbe": w["farbe"]})
	return out


## The tubes as nodes below [param parent]. Main thread only.
static func hang_tubes(list: Array, parent: Node3D) -> void:
	for t: Dictionary in list:
		var box: AABB = t["box"]
		var mesh := BoxMesh.new()
		mesh.size = box.size
		mesh.material = _tube_material(t["farbe"])
		var mi := MeshInstance3D.new()
		mi.name = "Neonroehre"
		mi.mesh = mesh
		mi.position = box.get_center()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi, true)


static func _tube_material(color: Color) -> StandardMaterial3D:
	if not _tube_materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = InteriorLook.NEON_INSIDE
		_tube_materials[color] = mat
	return _tube_materials[color]


## Box of the largest guest room on the ground floor (floor to ceiling); empty without one.
static func hall_box(ex: Dictionary, rooms: Array) -> AABB:
	var best := AABB()
	if not ex.has(FIELD):
		return best
	var high := float(ex.get("etagenhoehe_m", 3.0))
	for r: Dictionary in rooms:
		if int(r.get("etage", 0)) != 0 or not (r.has("x") and r.has("y")):
			continue
		var size := Vector3(
			float(r["x"][1]) - float(r["x"][0]), high, float(r["y"][1]) - float(r["y"][0])
		)
		if size.x * size.z > best.size.x * best.size.z:
			var mid := InteriorLights.room_center(r)
			best = AABB(
				mid + Vector3(-size.x * 0.5, float(r.get("boden_z", 0.0)), -size.z * 0.5), size
			)
	return best


## Lamps below the ceiling, about one per [param step] meters.
static func _grid(
	hall: AABB, step: float, color: Color, energy: float, reach: float
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var nx := maxi(roundi(hall.size.x / step), 1)
	var nz := maxi(roundi(hall.size.z / step), 1)
	for i: int in nx * nz:
		var at := Vector3((i % nx + 0.5) / nx, 0.0, (i / nx + 0.5) / nz) * hall.size
		var pos := hall.position + at + Vector3(0, hall.size.y - 0.9, 0)
		out.append(InteriorLights.one(pos, color, energy, reach))
	return out


## Evenly spaced points on the four walls: {pos (floor), innen, schritt (m), farbe}.
static func _walls(hall: AABB) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mid := hall.get_center() * Vector3(1, 0, 1) + Vector3(0, hall.position.y, 0)
	for side: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]:
		var along := side.cross(Vector3.UP)
		var length := absf(along.dot(hall.size))
		var n := maxi(roundi(length / WALL_STEP), 1)
		for k: int in n:
			var pos := mid + side * absf(side.dot(hall.size)) * 0.5
			pos += along * length * ((k + 0.5) / n - 0.5)
			var color := WALL_COLORS[out.size() % WALL_COLORS.size()]
			out.append({"pos": pos, "innen": -side, "schritt": length / n, "farbe": color})
	return out


static func _spots(ex: Dictionary) -> Array:
	var raw: Variant = ex.get(FIELD)
	var data: Variant = JSON.parse_string(raw) if raw is String else raw
	return (data as Dictionary).get("innen", []) if data is Dictionary else []


## Lights of a counter, a stage or a dance floor; [] for everything else.
static func _spot_lights(spot: Dictionary, hall: AABB) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := Vector3(float(spot["x"]), float(spot.get("z", 0.0)), -float(spot["y"]))
	var inward := _inward(at, hall)
	var along := inward.cross(Vector3.UP)
	match str(spot.get("art", "")):
		"theke":
			var length := float(spot.get("laenge", COUNTER_STEP))
			var n := maxi(roundi(length / COUNTER_STEP), 1)
			for k: int in n:
				var pos := at + inward * 1.8 + along * length * ((k + 0.5) / n - 0.5)
				pos.y += 2.3
				var color := NeonPalette.NEON_CYAN if k % 2 == 0 else NeonPalette.LAMP_WARM
				out.append(InteriorLights.one(pos, color, COUNTER_ENERGY, REACH))
		"buehne":
			var pos := at + inward * 2.0 + Vector3(0, 2.6, 0)
			out.append(InteriorLights.one(pos, NeonPalette.NEON_PINK, STAGE_ENERGY, REACH))
		"tanzflaeche":
			var part := Vector3(float(spot.get("breite", 4.0)), 0, float(spot.get("tiefe", 4.0)))
			for k: int in 2:
				var pos := at + part * (0.25 if k == 0 else -0.25) + Vector3(0, 3.2, 0)
				var color := NeonPalette.NEON_CYAN if k == 0 else NeonPalette.NEON_VIOLET
				out.append(InteriorLights.one(pos, color, FLOOR_ENERGY, REACH))
	return out


## From the nearest wall of [param hall] into the room.
static func _inward(at: Vector3, hall: AABB) -> Vector3:
	var gaps := {
		Vector3.RIGHT: at.x - hall.position.x,
		Vector3.LEFT: hall.end.x - at.x,
		Vector3.BACK: at.z - hall.position.z,
		Vector3.FORWARD: hall.end.z - at.z,
	}
	var best := Vector3.RIGHT
	for side: Vector3 in gaps:
		if gaps[side] < gaps[best]:
			best = side
	return best
