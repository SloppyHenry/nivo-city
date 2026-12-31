class_name InteriorGeneratedModel
extends InteriorModel
## Interior of a model without rooms of its own: floors generated from the
## building outline in Rust ([code]InteriorPlanNative.floor[/code]); here only
## meshes, collision and lights. Materials are made once on the main thread
## ([method prepare]), floors are built on a worker thread.

const NATIVE := &"InteriorPlanNative"
const HEIGHT := 3.0
const FILL := 0.9
const REACH := 9.0
## Box roles as in `interior/layout.rs`.
const GLASS := 3
const COLORS: Array[Color] = [
	NeonPalette.CURB,
	NeonPalette.STONE,
	NeonPalette.ROOF_PROP,
	NeonPalette.WINDOW_COOL,
	NeonPalette.SIDEWALK,
	NeonPalette.METAL,
	NeonPalette.TREE_TRUNK,
	NeonPalette.METAL_DARK,
]

static var _materials: Array[StandardMaterial3D] = []

var _rect := Rect2()
var _door_x := 0.0


static func from_entry(model_key: String, catalog_entry: Dictionary) -> InteriorGeneratedModel:
	var m := InteriorGeneratedModel.new()
	m.key = model_key
	m.entry = catalog_entry
	m.floor_height = HEIGHT
	m.floors = maxi(int(catalog_entry["etagen"]), 1)
	m._rect = catalog_entry["rect"]
	m._door_x = (catalog_entry["tueren"][0]["pos"] as Vector3).x
	var r := m._rect
	var height := m.floors * HEIGHT
	m.bounds = AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, height, r.size.y))
	m.inside = m.bounds
	var ground := m._plan(0)
	if bool(ground.get("has_lift", false)):
		m.lifts = [ground["lift"]]
		m.lift_facing = [Vector3.FORWARD]
	if not str(catalog_entry.get("geschaeft", "")).is_empty():
		var inner := r.grow(-0.2)
		m._furniture = InteriorFurniture.furnish(
			inner, m._door_x, catalog_entry["geschaeft"] == HouseKind.PUB
		)
	return m


## Creates the materials (main thread, before the first floor is built).
static func prepare() -> void:
	if not _materials.is_empty():
		return
	var colors := COLORS + NeonPalette.WINDOW_FRAMES
	for role: int in colors.size():
		var mat := StandardMaterial3D.new()
		mat.resource_name = "erzeugt_%d" % role
		mat.albedo_color = colors[role]
		mat.roughness = 0.9
		if role == GLASS:
			mat.albedo_color = Color(colors[role].darkened(0.6), InteriorLook.GLASS_ALPHA)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.roughness = 0.1
		_materials.append(mat)


func floor_data(index: int, _with_shell: bool) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	index = clampi(index, 0, floors - 1)
	var plan := _plan(index)
	var corners: PackedVector3Array = plan.get("blocks", PackedVector3Array())
	var roles: PackedInt32Array = plan.get("roles", PackedInt32Array())
	var by_role := {}
	var faces := PackedVector3Array()
	for i: int in roles.size():
		var surface: Array = by_role.get_or_add(
			roles[i], [PackedVector3Array(), PackedVector3Array()]
		)
		var verts: PackedVector3Array = surface[0]
		var normals: PackedVector3Array = surface[1]
		InteriorBoxes.add(corners[i * 2], corners[i * 2 + 1], verts, normals)
		surface[0] = verts
		surface[1] = normals
		faces.append_array(InteriorBoxes.faces(corners[i * 2], corners[i * 2 + 1]))
	var doors: Array = entry["tueren"] if index == 0 else []
	faces.append_array(InteriorCollision.faces_of([], doors, InteriorFurniture.FLOOR))
	var furniture := _furniture if index == 0 else []
	return {
		"etage": index,
		"meshes": [_mesh(by_role)] as Array[ArrayMesh],
		"huelle": [] as Array[ArrayMesh],
		"formen": [InteriorCollision.shape(faces)] as Array[Shape3D],
		"lichter": _lights_of(plan.get("lights", PackedVector3Array())),
		"moebel": furniture,
		"dreiecke": faces.size() / 3,
		"waende": RoomOccluder.walls([_surfaces(by_role)], doors),
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0,
	}


## Apartment doors of floor [param index] ({nr, pos, rein, breite, tiefe}, model local).
func units(index: int) -> Array:
	if not ClassDB.class_exists(NATIVE):
		return []
	return ClassDB.class_call_static(NATIVE, &"units", _rect, _door_x, floors, HEIGHT, index)


func _plan(index: int) -> Dictionary:
	if not ClassDB.class_exists(NATIVE):
		return {}
	return ClassDB.class_call_static(NATIVE, &"floor", _rect, _door_x, floors, HEIGHT, index)


## The surfaces by role as in [method InteriorMesh.surfaces].
static func _surfaces(by_role: Dictionary) -> Array:
	var out := []
	for role: int in by_role:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = by_role[role][0]
		out.append([arrays, _materials[role] if role < _materials.size() else null])
	return out


static func _mesh(by_role: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for role: int in by_role:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = by_role[role][0]
		arrays[Mesh.ARRAY_NORMAL] = by_role[role][1]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if role < _materials.size():
			mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[role])
	return mesh


static func _lights_of(points: PackedVector3Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Vector3 in points:
		out.append({"pos": p, "farbe": NeonPalette.LAMP_WARM, "energie": FILL, "weite": REACH})
	return out
