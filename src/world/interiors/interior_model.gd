class_name InteriorModel
extends RefCounted
## Data of an enterable model: metadata, interior meshes, lights
## and floor data. Thread-safe: [method from_scene] and [method floor_data]
## run in the background (no nodes in the tree, only resources). Materials
## are NEVER created or changed here: Godot then locks a global
## material mutex and waits for the main thread (deadlock). The
## indoor materials are set by [InteriorRoom] on the main thread ([InteriorLook]).

## GLB lights carry Blender watts (energy ~3000, range 4096 m): color stays, strength is normalized.
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 6.0
const MAX_LIGHTS := 8
## Fill light per room, so unlit corners aren't black.
const FILL_ENERGY := 0.4
const FILL_RANGE := 7.0
## Lamps of furniture: weaker and shorter than the ceiling lamps of an apartment.
const SLOT_ENERGY := 0.35
const SLOT_RANGE := 4.0
const CEILING_ENERGY := 1.5
const CEILING_RANGE := 8.0
## Fill lights of a whole house with stairs.
const MAX_FILL := 20
## The ground floor of a house with a basin reaches this far down (m).
const DUG := 6.0

var key := ""
var entry: Dictionary = {}
var floors := 1
var _levels := 1
## Footprint box of the interior (model local).
var bounds := AABB()
## Box of the walkable inside; signs, canopies and door parts in front of the wall don't count.
var inside := AABB()
var floor_height := 3.0
## Cabin centers of the elevators (Godot local, y = 0).
var lifts: Array[Vector3] = []
## Meshes of an elevator from the GLB (`kabine`, `tuer_l`, `tuer_r`, `anzeige`, `ruf`), the
## same for all of them; {} if the model has none.
var lift_parts: Dictionary = {}
## Facing of the cabin door per elevator (toward the nearest room, xz).
var lift_facing: Array[Vector3] = []
## Inner door leaves ([method InteriorLeaves.read]).
var leaves: Array[Dictionary] = []
var _inner: ArrayMesh = null
var _shell: ArrayMesh = null
var _extra: Array[ArrayMesh] = []
var _ceiling: ArrayMesh = null
var _unsplit := false
var _dug := false
var _inner_s: Array = []
var _shell_s: Array = []
var _extra_s: Array = []
var _ceiling_s: Array = []
var _rooms: Array = []
var _furniture: Array = []
var _lights: Array[Dictionary] = []
## Furniture from the list of the house ([HouseList]).
var pieces: Array[Dictionary] = []
## Apartment extras (zellen, hoehe_raum_m, lichtrollen, wand_slots).
var room_meta: Dictionary = {}


## Model from the loaded scene; null without a scene.
static func from_scene(
	model_key: String, scene: PackedScene, catalog_entry: Dictionary, read := {}
) -> InteriorModel:
	if scene == null:
		return null
	var m := InteriorModel.new()
	m.key = model_key
	m.entry = catalog_entry
	var root := scene.instantiate() as Node3D
	if read.is_empty():
		read = InteriorBake.read_for(root, model_key)
	m._read_meta(GlbMeta.extras(root))
	m._inner = InteriorMesh.part(root, InteriorMesh.INNEN)
	m._shell = InteriorMesh.part(root, InteriorMesh.AUSSEN)
	m.bounds = InteriorMesh.bounds_in(root, m._inner != null)
	if m._inner == null and m._shell == null and not m.is_instance():
		# Unsplit house: walls and rooms in one, door leaves placed by their nodes.
		m._extra_s = [
			GlbFlattener.surfaces_of(root, BuildingAssets.FAR_AND_MID + BuildingAssets.LEAVES, read)
		]
		m.bounds = InteriorMesh.bounds_of(m._extra_s[0])
		m._unsplit = true
	elif m._inner == null:  # Nur-Innen-Modell (Wohnung)
		for mesh: ArrayMesh in InteriorMesh.all_meshes(root):
			if String(mesh.resource_name).ends_with("_decke"):
				m._ceiling = mesh
			else:
				m._extra.append(mesh)
	m.inside = m._inner.get_aabb() if m._inner != null else m.bounds
	m._inner_s = InteriorMesh.surfaces(m._inner, read)
	m._shell_s = InteriorMesh.surfaces(m._shell, read)
	m._ceiling_s = InteriorMesh.surfaces(m._ceiling, read)
	for mesh: ArrayMesh in m._extra:
		m._extra_s.append(InteriorMesh.surfaces(mesh, read))
	m.lift_parts = InteriorMesh.lift_parts(root)
	m._face_lifts()
	if not m._unsplit:
		m.leaves = InteriorLeaves.read(root)
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		m._lights.append({"pos": _local_pos(root, light), "farbe": light.light_color})
	root.free()
	if m.pieces.is_empty():
		m._furniture = InteriorFurniture.plan(m._rooms, catalog_entry)
	return m


## Special location with a fade (prison, court, apartment) instead of seamless.
func is_instance() -> bool:
	return bool(entry.get("instanz", false))


## Floor data {etage, meshes, huelle, formen, lichter, moebel, dreiecke, ms}. [with_shell]:
## also draw the outer shell (instance); otherwise only as collision.
func floor_data(index: int, with_shell: bool) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	index = clampi(index, 0, floors - 1)
	var y0 := index * floor_height - (DUG if _dug and index == 0 else 0.0)
	var y1 := y0 + floor_height if floors > 1 else 1000.0
	var visual: Array[ArrayMesh] = []
	var solid := []
	var tris := 0
	for pair: Array in _parts(with_shell):
		var cut := pair[1] as Array if floors == 1 else InteriorMesh.slice_surfaces(pair[1], y0, y1)
		solid.append(cut)
		if bool(pair[0]) and not cut.is_empty():
			visual.append(InteriorMesh.to_mesh(cut))
			tris += InteriorMesh.surface_triangles(cut)
	var doors: Array = entry.get("tueren", []) if index == 0 else []
	var faces := InteriorCollision.faces_of(solid, doors, _door_floor())
	var furniture := _furniture if index == 0 else []
	if stair_levels() > 0:  # lid: stairs must not lead onto the roof
		faces.append_array(InteriorBoxes.lid(bounds, (_levels - 1) * floor_height + 2.4))
	# Shell of this floor for drawing while the figure is inside (the city shell
	# is off then). Not in instances, there it is already in [visual].
	var shell_parts: Array[ArrayMesh] = []
	if _shell != null and not with_shell:
		shell_parts.append(InteriorMesh.to_mesh(solid[1 if _inner != null else 0]))
	if _unsplit:
		shell_parts = visual
		visual = []
	var ceiling_parts: Array[ArrayMesh] = []
	if not _ceiling_s.is_empty():
		ceiling_parts.append(InteriorMesh.to_mesh(_ceiling_s))
	return {
		"etage": index,
		"meshes": visual,
		"huelle": shell_parts,
		"decke": ceiling_parts,
		"formen": [InteriorCollision.shape(faces)] as Array[Shape3D],
		"lichter": _floor_lights(index, y0, y1),
		"moebel": furniture,
		"einrichtung": HouseList.on_floor(pieces, index, floors == 1),
		"dreiecke": tris,
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0,
	}


func floor_y(index: int) -> float:
	return index * floor_height + 0.3


## Floors of a whole house with stairs (one slice, but several levels), else 0.
func stair_levels() -> int:
	return _levels if floors == 1 else 0


## Pairs [draw?, surfaces]: inner both, shell visible only in instances.
func _parts(with_shell: bool) -> Array[Array]:
	var out: Array[Array] = []
	if _inner != null:
		out.append([true, _inner_s])
	if _shell != null:
		out.append([with_shell, _shell_s])
	for surfs: Array in _extra_s:
		out.append([true, surfs])
	return out


## Height of the inner floor at the first door: that of the closest ground floor
## room (raised stages deeper inside must not lift the door ramp).
func _door_floor() -> float:
	var doors: Array = entry.get("tueren", [])
	var at: Vector3 = doors[0]["pos"] if not doors.is_empty() else Vector3.ZERO
	var top := 0.0
	var best := INF
	for r: Variant in _rooms:
		var room := r as Dictionary
		var c := _room_center(room)
		var d := Vector2(c.x - at.x, c.z - at.z).length()
		if int(room.get("etage", 0)) == 0 and d < best:
			best = d
			top = float(room.get("boden_z", 0.0))
	return top


## Cabin door faces the nearest room of floor 0 that doesn't contain the elevator.
func _face_lifts() -> void:
	for l: Vector3 in lifts:
		var best := Vector3.FORWARD
		var best_d := INF
		for r: Variant in _rooms:
			var c := _room_center(r as Dictionary)
			var d := Vector2(c.x - l.x, c.z - l.z)
			if (
				int((r as Dictionary).get("etage", 0)) != 0
				or d.length() < 0.8
				or d.length() >= best_d
			):
				continue
			best_d = d.length()
			best = Vector3(signf(d.x), 0, 0) if absf(d.x) > absf(d.y) else Vector3(0, 0, signf(d.y))
		lift_facing.append(best)


static func _room_center(room: Dictionary) -> Vector3:
	var xs: Array = room.get("x", [0.0, 0.0])
	var ys: Array = room.get("y", [0.0, 0.0])
	return Vector3((float(xs[0]) + float(xs[1])) * 0.5, 0.0, -(float(ys[0]) + float(ys[1])) * 0.5)


## Light list of the floor: GLB lights in the band (normalized) and a fill light per room.
func _floor_lights(index: int, y0: float, y1: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in _lights:
		var y := (l["pos"] as Vector3).y
		if y >= y0 and y <= y1 and out.size() < MAX_LIGHTS:
			(
				out
				. append(
					{
						"pos": l["pos"],
						"farbe": l["farbe"],
						"energie": l.get("energie", LIGHT_ENERGY),
						"weite": l.get("weite", LIGHT_RANGE),
					}
				)
			)
	var filled := 0
	for r: Variant in _fill_order():
		var room := r as Dictionary
		if (floors > 1 and int(room.get("etage", 0)) != index) or filled >= MAX_FILL:
			continue
		filled += 1
		var p := _room_center(room) + Vector3(0, float(room.get("boden_z", 0.25)) + 2.0, 0)
		out.append(
			{"pos": p, "farbe": NeonPalette.LAMP_WARM, "energie": FILL_ENERGY, "weite": FILL_RANGE}
		)
	return out


## Rooms for fill lights: halls first, so every level of a stair house gets one.
func _fill_order() -> Array:
	var halls := _rooms.filter(func(r: Dictionary) -> bool: return r.get("typ") == "flur")
	var rest := _rooms.filter(func(r: Dictionary) -> bool: return r.get("typ") != "flur")
	return halls + rest


func _read_meta(ex: Dictionary) -> void:
	floor_height = float(ex.get("etagenhoehe_m", 3.0))
	_dug = ex.has(BuildingPlaces.WATER)
	pieces = HouseList.read(ex)
	_levels = maxi(int(ex.get("etagen", 1)), 1)
	floors = 1 if bool(entry.get("ganz", false)) else _levels
	room_meta = {
		"zellen": _json(ex, "zellen_json"),
		"breite_m": float(ex.get("breite_m", 0.0)),
		"tiefe_m": float(ex.get("tiefe_m", 0.0)),
		"hoehe_raum_m": float(ex.get("hoehe_raum_m", 2.6)),
		"boden_hoehe_m": float(ex.get("boden_hoehe_m", 0.05)),
		"wand_slots": _json(ex, "wand_slots_json"),
		"lichtrollen": _json(ex, "lichtrollen"),
	}
	var rooms: Variant = _json(ex, "raeume")
	_rooms = rooms as Array if rooms is Array else []
	if _rooms.is_empty():  # apartments: one room over the whole model
		var hx := float(ex.get("breite_m", 4.0)) * 0.5
		var hz := float(ex.get("tiefe_m", 4.0)) * 0.5
		_rooms = [{"etage": 0, "x": [-hx, hx], "y": [-hz, hz], "boden_z": 0.05}]
	_read_slots(_json(ex, "licht_slots_json"), float(ex.get("hoehe_raum_m", 2.6)))
	var raw: Variant = _json(ex, "aufzuege")
	if raw is Array:
		for l: Variant in raw:
			var d := l as Dictionary
			lifts.append(Vector3(float(d.get("x", 0.0)), 0.0, -float(d.get("y", 0.0))))


## Apartments: light slots (Blender x/y, without z = below the ceiling) as warm lamps.
func _read_slots(slots: Variant, ceiling: float) -> void:
	if not slots is Array:
		return
	for sl: Variant in slots:
		var d := sl as Dictionary
		var z: Variant = d.get("z_m")
		var y := float(z) if z != null else ceiling - 0.6
		var pos := Vector3(float(d.get("x_m", 0.0)), y, -float(d.get("y_m", 0.0)))
		_lights.append(
			{
				"pos": pos,
				"farbe": NeonPalette.LAMP_WARM,
				"energie": CEILING_ENERGY,
				"weite": CEILING_RANGE
			}
		)


static func _json(ex: Dictionary, field: String) -> Variant:
	var raw: Variant = ex.get(field, "")
	if typeof(raw) != TYPE_STRING or (raw as String).is_empty():
		return raw
	return JSON.parse_string(raw as String)


## Position of [node] relative to [root] (without a tree: chain of parents).
static func _local_pos(root: Node3D, node: Node3D) -> Vector3:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf.origin
