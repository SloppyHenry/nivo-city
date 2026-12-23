class_name VehicleModels
extends RefCounted
## Car models (GLBs in `assets/models/fahrzeuge/`).
##
## For AI cars every type is flattened once into two meshes (near and far LOD)
## with two surfaces each: a plain surface (vertex colours, the `lack` role is
## marked and gets the per-car paint as an instance shader parameter) and a glow
## surface (vertex colour as emission). Wheels stay out of the body and are
## drawn by [VehicleWheels] as one MultiMesh per type, so they can roll.
## The GLB front is −Z; the game's cars face +Z, so every model position here
## is already turned by 180° around y ([method to_car]).

const PATH := "res://assets/models/fahrzeuge/%s.glb"
const BODY_SHADER: Shader = preload("res://assets/shaders/vehicle_body.gdshader")

## AI traffic types; some cars are buses instead ([method ai_type_for]).
const AI_TYPES: Array[StringName] = VehicleTypes.AI_TRAFFIC
## The player's car (A3.2).
const PLAYER_TYPE: StringName = &"car_jdm_coupe"

## Parts that never go into the AI body: moving lights and far LOD ([BusModels]: interior).
const AI_SKIP: PackedStringArray = [
	"_fern", "_armaturen", "_blinker_l", "_blinker_r", "_bremslicht"
]
## Marker in the part name of a wheel (`<type>_rad_vl` …).
const WHEEL_MARK := "_rad_"
## Fallback far-LOD distance when the GLB has none.
const FAR_DEFAULT: float = 55.0
## Phone holder (vent) relative to the steering wheel (+x = driver side): inward and up.
const PHONE_FROM_WHEEL := Vector3(-0.32, 0.12, 0.12)
## Brake light size when a model has no `bremslicht` part.
const BRAKE_FALLBACK_SIZE := Vector3(1.2, 0.08, 0.05)

## Type -> Model (loaded on first use).
static var _cache: Dictionary = {}


## One car type: measurements and the meshes built from the GLB.
class Model:
	extends RefCounted
	var typ: StringName
	var laenge_m: float = 4.0
	var breite_m: float = 1.8
	var hoehe_m: float = 1.4
	var radstand_m: float = 2.6
	var far_from_m: float = FAR_DEFAULT
	## Headlights in the car frame (+z front).
	var scheinwerfer_m: Array[Vector3] = []
	## Centre of the brake light in the car frame.
	var bremslicht_m: Vector3 = Vector3.ZERO
	## Phone holder at the vent in the car frame.
	var handy_anker: Vector3 = Vector3.ZERO
	## Centre of the steering wheel in the car frame (driver's view); INF without one.
	var lenkrad_m: Vector3 = Vector3.INF
	## Wheels: position in the car frame, radius, right side (mirrored).
	var rad_pos: Array[Vector3] = []
	var rad_radius: Array[float] = []
	var rad_rechts: Array[bool] = []
	var body_near: ArrayMesh = null
	var body_far: ArrayMesh = null
	## Articulated bus: rear section (bends at [member gelenk]), else null.
	var body_rear: ArrayMesh = null
	var gelenk: Vector3 = Vector3.ZERO
	## Joint to rear axle in m (how fast the rear section follows).
	var rear_len: float = 0.0
	var rad_hinten: Array[bool] = []
	var rad_lenkbar: Array[bool] = []
	var wheel: ArrayMesh = null

	## Mean wheel radius (for rolling).
	func radius() -> float:
		var sum := 0.0
		for r: float in rad_radius:
			sum += r
		return sum / maxf(1.0, float(rad_radius.size()))


## GLB position (front −Z) to the car frame (front +Z).
static func to_car(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, -v.z)


## The model of [param typ]; loads and flattens the GLB on first use.
## null if the GLB is missing.
static func model(typ: StringName) -> Model:
	if _cache.has(typ):
		return _cache[typ]
	var scene := load(path_of(typ)) as PackedScene
	if scene == null:
		push_error("VehicleModels: missing GLB %s" % typ)
		return null
	var root := scene.instantiate() as Node3D
	var m := _read(typ, root)
	root.free()
	_cache[typ] = m
	return m


## Deterministic AI type for the [param n]-th car (same on server and guests).
static func ai_type_for(n: int) -> StringName:
	if VehicleTypes.SERVICE.has(n):
		return VehicleTypes.SERVICE[n]
	var h: int = absi(hash(n * 7919 + 17))
	if h % BusModels.EVERY == 0:
		return BusModels.TYPES[(h / BusModels.EVERY) % BusModels.TYPES.size()]
	return AI_TYPES[h % AI_TYPES.size()]


static func path_of(typ: StringName) -> String:
	typ = BusModels.FORMER.get(typ, typ)
	return (BusModels.PATH if BusModels.is_bus(typ) else PATH) % typ


## The GLB scene of [param typ] as a fresh instance (player car, previews).
static func instantiate(typ: StringName) -> Node3D:
	var scene := load(path_of(typ)) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


## Material resource name -> role (`lack`, `lack2`, `neon_akzent`, …).
static func light_roles(root: Node) -> Dictionary:
	var roles: Variant = GlbMeta.json_extra(root, &"lichtrollen")
	return roles as Dictionary if roles is Dictionary else {}


## Whether traffic gives [param typ] a random paint; service cars, taxis and buses
## (extra `nivo_farbbar`) keep the colours of their model.
static func paintable(typ: StringName, root: Node) -> bool:
	return not BusModels.is_bus(typ) and str(GlbMeta.extras(root).get("nivo_farbbar")) != "False"


## Reads measurements and builds the meshes.
static func _read(typ: StringName, root: Node3D) -> Model:
	var m := Model.new()
	m.typ = typ
	var e := GlbMeta.extras(root)
	m.laenge_m = float(e.get("laenge_m", m.laenge_m))
	m.breite_m = float(e.get("breite_m", m.breite_m))
	m.hoehe_m = float(e.get("hoehe_m", m.hoehe_m))
	m.radstand_m = float(e.get("radstand_m", m.radstand_m))
	m.far_from_m = float(GlbMeta.lod(root).get("fern_ab_m", FAR_DEFAULT))
	var lights: Variant = GlbMeta.json_extra(root, &"scheinwerfer_m")
	if lights == null:
		lights = GlbMeta.json_extra(root, &"scheinwerfer_json")
	if lights is Array:
		for p: Variant in lights:
			m.scheinwerfer_m.append(to_car(GlbMeta.to_godot(p as Array)))
	var lack := PackedStringArray()
	if paintable(typ, root):
		lack = _role_names(light_roles(root), "lack")
	m.body_near = _flatten(root, lack, false)
	m.body_far = _flatten(root, lack, true)
	_read_wheels(m, root, lack)
	_read_rear(m, root, lack)
	m.bremslicht_m = _brake_centre(m, root)
	m.lenkrad_m = _wheel_centre(root)
	m.handy_anker = (
		VehicleParts.PHONE_MOUNT if m.lenkrad_m == Vector3.INF else m.lenkrad_m + PHONE_FROM_WHEEL
	)
	return m


## Material names that have [param role].
static func _role_names(roles: Dictionary, role: String) -> PackedStringArray:
	var out := PackedStringArray()
	for k: Variant in roles:
		if str(roles[k]) == role:
			out.append(str(k))
	return out


## Wheel positions/radii and one shared wheel mesh (from the first wheel).
static func _read_wheels(m: Model, root: Node3D, lack: PackedStringArray) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not _is_wheel(mi.name):
			continue
		var rel := GlbFlattener._relative(mi, root)
		m.rad_pos.append(to_car(rel.origin))
		m.rad_radius.append(float(GlbMeta.extras(mi).get("radius_m", 0.3)))
		m.rad_rechts.append(rel.origin.x > 0.0)
		m.rad_hinten.append(BusModels.on_rear(mi, root))
		m.rad_lenkbar.append(bool(GlbMeta.extras(mi).get("lenkbar", rel.origin.z < 0.0)))
		if m.wheel == null:
			var b := _buckets()
			_add_mesh(b, mi.mesh, Transform3D.IDENTITY, lack)
			m.wheel = _to_mesh(b)


## Articulated bus: the rear section as its own mesh and its joint.
static func _read_rear(m: Model, root: Node3D, lack: PackedStringArray) -> void:
	var joint := BusModels.rear_node(root)
	if joint == null:
		return
	m.gelenk = to_car(GlbFlattener._relative(joint, root).origin)
	m.body_rear = _flatten(root, lack, false, true)
	for i: int in m.rad_pos.size():
		if m.rad_hinten[i]:
			m.rear_len = maxf(m.rear_len, m.gelenk.z - m.rad_pos[i].z)


static func _is_wheel(n: String) -> bool:
	return n.contains(WHEEL_MARK)


## Centre of the brake light part (car frame); fallback at the rear.
static func _brake_centre(m: Model, root: Node3D) -> Vector3:
	var parts := root.find_children("*_bremslicht", "MeshInstance3D", true, false)
	var part := parts[0] as MeshInstance3D if not parts.is_empty() else null
	if part == null:
		return Vector3(0.0, m.hoehe_m * 0.55, -m.laenge_m * 0.5)
	var rel := GlbFlattener._relative(part, root)
	return to_car(rel * part.mesh.get_aabb().get_center())


## Centre of the steering wheel in the car frame; INF if the model has none.
static func _wheel_centre(root: Node3D) -> Vector3:
	var wheel := GlbMeta.find_part(root, "_lenkrad") as MeshInstance3D
	if wheel == null:
		return Vector3.INF
	var rel := GlbFlattener._relative(wheel, root)
	return to_car(rel * wheel.mesh.get_aabb().get_center())


## Flattens the body: near = everything but wheels/interior/far mesh (and the rear
## section, which [param rear] selects alone), far = only the `_fern` part (with wheels).
static func _flatten(root: Node3D, lack: PackedStringArray, far: bool, rear := false) -> ArrayMesh:
	var b := _buckets()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var is_far := GlbFlattener._skipped(mi, root, ["_fern"])
		if far != is_far:
			continue
		if not far and (_is_wheel(mi.name) or GlbFlattener._skipped(mi, root, AI_SKIP)):
			continue
		if not far and (BusModels.skipped(mi, root) or BusModels.on_rear(mi, root) != rear):
			continue
		var rel := GlbFlattener._relative(mi, root)
		_add_mesh(b, mi.mesh, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * rel, lack)
	return _to_mesh(b)


## Empty plain and glow buckets.
static func _buckets() -> Dictionary:
	return {
		"plain": {"arrays": GlbFlattener._empty_arrays()},
		"glow": {"arrays": GlbFlattener._empty_arrays()},
	}


## Sorts the surfaces of [param mesh] into the buckets. Vertex colour: sRGB
## colour; plain alpha 0 = paint (`lack`); UV.x = emission energy (glow),
## UV.y = 1 for glass (glossier).
static func _add_mesh(b: Dictionary, mesh: Mesh, rel: Transform3D, lack: PackedStringArray) -> void:
	for s: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		var arrays := mesh.surface_get_arrays(s)
		var name := mat.resource_name if mat != null else ""
		var glow := mat != null and mat.emission_enabled
		var colour := Color.WHITE
		var uv := Vector2.ZERO
		if mat != null:
			colour = mat.emission if glow else mat.albedo_color
		if glow:
			uv.x = mat.emission_energy_multiplier
		else:
			colour.a = 0.0 if lack.has(name) else 1.0
			uv.y = 1.0 if name.begins_with("vx_glas") else 0.0
		var bucket: Dictionary = b["glow" if glow else "plain"]
		var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var uvs := PackedVector2Array()
		uvs.resize(count)
		uvs.fill(uv)
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		GlbFlattener._append_surface(bucket, arrays, rel, colour)


## Builds the ArrayMesh with one shared material per bucket.
static func _to_mesh(b: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: String in ["plain", "glow"]:
		var arrays: Array = b[key]["arrays"]
		if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(key == "glow"))
	return mesh


static var _materials: Dictionary = {}


## The shared body material (plain or glow).
static func material(glow: bool) -> ShaderMaterial:
	if not _materials.has(glow):
		var mat := ShaderMaterial.new()
		mat.shader = BODY_SHADER
		mat.set_shader_parameter(&"leuchtend", glow)
		_materials[glow] = mat
	return _materials[glow]
