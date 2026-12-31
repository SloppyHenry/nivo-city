class_name InteriorModel
extends RefCounted
## Data of an enterable model: metadata, interior meshes, lights and floor data. Thread-safe:
## [method from_scene] and [method floor_data] run in the background (no nodes in the tree, only
## resources). Materials are NEVER created or changed here: Godot then locks a global material
## mutex and waits for the main thread (deadlock). The indoor materials are set by
## [InteriorRoom] on the main thread ([InteriorLook]).

## Lamps of furniture: weaker and shorter than the ceiling lamps of an apartment.
const SLOT_ENERGY := 0.35
const SLOT_RANGE := 4.0
const CEILING_ENERGY := 1.5
const CEILING_RANGE := 8.0
## The ground floor of a house with a basin or a cellar reaches this far down (m).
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
## Cabin and gates of a hoist that really rides ([InteriorHoist]); {} for normal elevators.
var hoist: Dictionary = {}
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
## Lights and neon tubes of a pub or club ([VenueLights]).
var _venue: Array[Dictionary] = []
var _tubes: Array[Dictionary] = []
## Lights of a cinema ([HallLights]), instead of the model's own as they are.
var _halls: Array[Dictionary] = []
## Apartment extras (zellen, hoehe_raum_m, lichtrollen, wand_slots).
var room_meta: Dictionary = {}
var stairwell: InteriorStairwell = null  ## Only where one floor stands at a time.


## Model from the loaded scene; null without a scene.
static func from_scene(
	model_key: String, scene: PackedScene, catalog_entry: Dictionary, read := {}
) -> InteriorModel:
	if scene == null:
		return null
	var m := InteriorModel.new()
	m.key = model_key
	m.entry = catalog_entry
	var root := RideModel.standing(model_key, scene)
	ShopLettering.take(root, model_key, SettingsOptions.DEFAULT_LANGUAGE)  # any: all letters go
	if read.is_empty():
		read = InteriorBake.read_for(root, model_key)
	var extras := GlbMeta.extras(root)
	m._read_meta(extras)
	m._inner = InteriorMesh.part(root, InteriorMesh.INNEN)
	m._shell = InteriorMesh.part(root, InteriorMesh.AUSSEN)
	m.bounds = InteriorMesh.bounds_in(root, m._inner != null)
	if m._inner == null and m._shell == null and not m.is_instance():
		# Unsplit house: walls and rooms in one, door leaves placed by their nodes.
		m._extra_s = [
			GlbFlattener.surfaces_of(root, BuildingAssets.FAR_AND_MID + RideModel.doors(root), read)
		]
		m.bounds = InteriorMesh.bounds_of(m._extra_s[0])
		m._unsplit = true
	elif m._inner == null:  # Nur-Innen-Modell (Wohnung)
		for mesh: ArrayMesh in InteriorMesh.all_meshes(root):
			if String(mesh.resource_name).ends_with("_decke"):
				m._ceiling = mesh
			else:
				m._extra.append(mesh)
	var inner := InteriorMesh.surfaces(m._inner, read)
	inner = InteriorMesh.placed(root, InteriorMesh.INNEN, inner)
	m._inner_s = StairSpine.plastered(extras, inner)
	m._shell_s = InteriorMesh.placed(
		root, InteriorMesh.AUSSEN, InteriorMesh.surfaces(m._shell, read)
	)
	m._shell_s = LighthouseShaft.open(m.key, m._shell_s)
	m._shell_s += InteriorStill.shut_doors(root, read) if m._shell != null else []
	m.inside = m.bounds
	if m._inner != null:
		m.inside = InteriorRooms.around(m, InteriorMesh.bounds_of(m._inner_s))
	m._ceiling_s = InteriorMesh.surfaces(m._ceiling, read)
	if m._inner != null and InteriorMesh.part(root, InteriorMesh.MOEBEL) != null:
		m._extra.append(InteriorMesh.part(root, InteriorMesh.MOEBEL))
	for mesh: ArrayMesh in m._extra:
		m._extra_s.append(InteriorMesh.surfaces(mesh, read))
	m._extra_s.append_array(InteriorStill.surfaces(root, m.key, read))
	m.lift_parts = InteriorMesh.lift_parts(root)
	m.lift_facing = LiftFacing.of(root, m.lifts, m._rooms)
	if not InteriorHoist.layout(m.key).is_empty():
		m.hoist = InteriorHoist.parts_of(root)
	if not m._unsplit or RideModel.known(m.key):
		m.leaves = InteriorLeaves.read(root)
	if m._inner != null:
		var cellar := InteriorCellar.surfaces(root, InteriorLeaves.names(root), read)
		if not cellar.is_empty():
			m._extra_s.append(cellar)
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		var one := {"pos": _local_pos(root, light), "farbe": light.light_color}
		m._lights.append(one.merged({"name": String(light.name)}))
	m._lights = InteriorCellar.thinned(m._lights)
	m._halls = HallLights.plan(extras, m._lights, m._rooms)
	root.free()
	m.stairwell = InteriorStairwell.of(extras, m, m._inner_s, m._shell_s)
	var lists: Array = [m._inner_s] + m._extra_s
	if not StoreRooms.clear(m.key, lists, InteriorStairwell.walled(m)) and m.pieces.is_empty():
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
	if stair_levels() > 0 and not room_meta["dach_offen"]:  # lid: no stairs onto the roof
		faces.append_array(InteriorRooms.lid(bounds, _rooms, (_levels - 1) * floor_height))
	# Shell of this floor for drawing while the figure is inside (the city shell
	# is off then). Not in instances, there it is already in [visual].
	var shell_parts: Array[ArrayMesh] = []
	if _shell != null and not with_shell:
		shell_parts.append(InteriorMesh.to_mesh(solid[1 if _inner != null else 0]))
	if _unsplit:
		shell_parts = visual
		visual = []
	var ceiling_parts := [] if _ceiling_s.is_empty() else [InteriorMesh.to_mesh(_ceiling_s)]
	var data := {
		"etage": index,
		"meshes": visual,
		"huelle": shell_parts,
		"decke": ceiling_parts,
		"formen": [InteriorCollision.shape(faces)] as Array[Shape3D],
		"lichter": _floor_lights(index, y0, y1),
		"neon": _tubes,
		"moebel": _furniture if index == 0 else [],
		"einrichtung": HouseList.on_floor(pieces, index, floors == 1),
		"dreiecke": tris,
		"waende": RoomOccluder.walls(solid, doors),
	}
	if stairwell != null and not with_shell:
		stairwell.add_to(data, self)
	data["ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	return data


func rooms() -> Array:
	return _rooms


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
		var c := InteriorLights.room_center(room)
		var d := Vector2(c.x - at.x, c.z - at.z).length()
		if int(room.get("etage", 0)) == 0 and d < best:
			best = d
			top = float(room.get("boden_z", 0.0))
	return top


## Light list of the floor: GLB lights in the band, a fill light in rooms without, those of a venue.
func _floor_lights(index: int, y0: float, y1: float) -> Array[Dictionary]:
	if not _halls.is_empty():
		return _halls
	var own := InteriorLights.between(_lights, y0, y1)
	var level := index if floors > 1 else -1
	return InteriorLights.plan(own, _rooms, level, floor_height, not _venue.is_empty()) + _venue


func _read_meta(ex: Dictionary) -> void:
	floor_height = float(ex.get("etagenhoehe_m", 3.0))
	_dug = ex.has(BuildingPlaces.WATER) or not InteriorCellar.rooms(ex).is_empty()
	pieces = StoreRefit.emptied(key, HouseList.read(ex))
	pieces = GuestPictures.hung(key, HarbourModels.furnished(key, pieces))
	_levels = maxi(int(ex.get("etagen", 1)), 1)
	floors = 1 if bool(entry.get("ganz", false)) else _levels
	room_meta = {
		"zellen": _json(ex, "zellen_json"),
		"breite_m": float(ex.get("breite_m", 0.0)),
		"tiefe_m": float(ex.get("tiefe_m", 0.0)),
		"hoehe_raum_m": float(ex.get("hoehe_raum_m", 2.6)),
		"boden_hoehe_m": float(ex.get("boden_hoehe_m", 0.05)),
		"wand_slots": _json(ex, "wand_slots_json"),
		"dach_offen": bool(ex.get("dach_offen", false)) or RideModel.known(key),  # stairs outside
		"lichtrollen": _json(ex, "lichtrollen"),
	}
	var rooms: Variant = _json(ex, "raeume")
	_rooms = InteriorRooms.lifted(rooms, ex) if rooms is Array else []
	_rooms.append_array(InteriorCellar.rooms(ex))
	if _rooms.is_empty():  # apartments: one room over the whole model
		var hx := float(ex.get("breite_m", 4.0)) * 0.5
		var hz := float(ex.get("tiefe_m", 4.0)) * 0.5
		_rooms = [{"etage": 0, "x": [-hx, hx], "y": [-hz, hz], "boden_z": 0.05}]
	_venue = VenueLights.plan(ex, _rooms)
	_tubes = VenueLights.tubes(ex, _rooms)
	_read_slots(_json(ex, "licht_slots_json"), float(ex.get("hoehe_raum_m", 2.6)))
	var raw: Variant = _json(ex, "aufzuege")
	for d: Dictionary in raw if raw is Array else []:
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
	return JSON.parse_string(raw) if raw is String and not raw.is_empty() else raw


## Position of [node] relative to [root] (without a tree: chain of parents).
static func _local_pos(root: Node3D, node: Node3D) -> Vector3:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf.origin
