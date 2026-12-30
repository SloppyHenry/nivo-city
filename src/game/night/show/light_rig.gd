class_name LightRig
extends Node3D
## The lamps of one club or stage with their light: draws what `LightShowNative` (Rust,
## native/rust/src/show) computes. Every part is one [MultiMesh] per kind of lamp, so a hall
## with hundreds of lamps costs hardly more draw calls than a club. Sits at the house.

const NATIVE := &"LightShowNative"
## Lamp models from the stage kit: `<kind>.glb` with `_fuss`, `_buegel`, `_kopf`, `_linse`.
const MODEL := "res://assets/models/innen/technik/technik_%s.glb"
## Lamp lists of houses that don't carry `technik_json` themselves yet.
const LIST := "res://resources/lichtshow/%s.json"
const FIELD := &"technik_json"
const LENS := preload("res://src/game/night/show/lamp_lens.gdshader")
const CONE := preload("res://src/game/night/show/light_cone.gdshader")
const LASER := preload("res://src/game/night/show/laser_beam.gdshader")
const SPOT := preload("res://src/game/night/show/light_spot.gdshader")
## Order fixed by `PALETTE` in lamp.rs.
const PALETTE: Array[Color] = [
	NeonPalette.NEON_CYAN,
	NeonPalette.NEON_VIOLET,
	NeonPalette.NEON_PINK,
	NeonPalette.NEON_YELLOW,
	NeonPalette.NEON_GREEN,
	NeonPalette.LAMP_SOFT,
]
## Lights on the bar, the blinder … ([constant LENS]).
const FIELDS := {"led_bar": 12}
## Real lights per `light_quality`, none with shadows; from MEDIUM on also spots on the floor.
const LIGHTS: Array[int] = [0, 2, 4, 4]
const LIGHT_ENERGY := 2.2
const LIGHT_REACH := 7.5

var _show: RefCounted
## Buffer source -> multimesh: [method, kind or "", MultiMesh].
var _moving: Array[Array] = []
var _lights: Array[OmniLight3D] = []
var _spots: MultiMeshInstance3D
var _walls: Array[LedWall] = []
var _balls: Array[DiscoBall] = []
var _last_ms := 0
## Parts that don't turn: [kind, MultiMesh]; how far their trusses are lowered.
var _fixed: Array[Array] = []
var _lowered := 0.0


## What the model [param root] says about its lamps: {liste, saal}. Kept in
## [member BuildingMeshCache.lamps]: loading a house just to ask stopped the picture at every club.
static func read(root: Node) -> Dictionary:
	var ex := GlbMeta.extras(root)
	var own: Variant = ex.get(FIELD, "")
	var rooms: Variant = ex.get("raeume", [])
	if rooms is String:
		rooms = JSON.parse_string(rooms)
	var hall := VenueLights.hall_box(ex, rooms) if rooms is Array else AABB()
	return {"liste": own if own is String else "", "saal": hall}


## The lamp list of the house [param model] with [param own] in the model; "" if it has none.
static func list_of(model: String, own: String) -> String:
	if not own.is_empty():
		return own
	var path := LIST % model.get_file()
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


## LED walls of the house: from its own list [param list] or, where that names none, from the
## file for it.
static func walls_of(model: String, list: String) -> Array:
	var own: Dictionary = JSON.parse_string(list)
	if own.has("flaechen"):
		return own["flaechen"]
	var path := LIST % model.get_file()
	if not FileAccess.file_exists(path):
		return []
	return (JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary).get(
		"flaechen", []
	)


## The rig of the house [param model]; null without lamps or library.
static func of(model: String, seed_value: int) -> LightRig:
	if not ClassDB.class_exists(NATIVE):
		return null
	var lamps: Dictionary = BuildingAssets.part(model, "lamps", {})
	var list := list_of(model, str(lamps.get("liste", "")))
	if list.is_empty():
		return null
	var rig := LightRig.new()
	if not rig._build(list, lamps.get("saal", AABB()), seed_value):
		rig.free()
		return null
	rig._balls = DiscoBall.all(
		(JSON.parse_string(list) as Dictionary)["lampen"], MODEL % DiscoBall.KIND
	)
	for ball: DiscoBall in rig._balls:
		rig.add_child(ball)
	for entry: Dictionary in walls_of(model, list):
		var wall := LedWall.of(entry)
		rig._walls.append(wall)
		rig.add_child(wall)
	return rig


func _build(list: String, hall: AABB, seed_value: int) -> bool:
	var models := {}
	var joints := {}
	for lamp: Dictionary in (JSON.parse_string(list) as Dictionary).get("lampen", []):
		var kind := str(lamp["art"])
		if models.has(kind) or not ResourceLoader.exists(MODEL % kind):
			continue
		var root := (load(MODEL % kind) as PackedScene).instantiate() as Node3D
		models[kind] = root
		joints[kind] = _joints(root)
	var colors := PackedColorArray()
	for c: Color in PALETTE:
		colors.append(c.srgb_to_linear())
	_show = ClassDB.class_call_static(
		NATIVE, &"create", list, JSON.stringify(joints), hall, colors, seed_value
	)
	if _show != null:
		for kind: String in _show.call(&"kinds"):
			if models.has(kind):
				_add_kind(kind, models[kind])
		_add_light_meshes()
	for root: Node in models.values():
		root.free()
	return _show != null


## Heights of the joints and the beam angle of a lamp model, as `rig.rs` reads them.
static func _joints(root: Node3D) -> Dictionary:
	var out := {}
	for part: String in ["buegel", "kopf", "linse"]:
		var node := GlbMeta.find_part(root, "_" + part)
		if node != null:
			out[part] = node.position.y
	var about: Variant = GlbMeta.json_extra(root, FIELD)
	if about is Dictionary:
		out["strahl_grad"] = float((about as Dictionary).get("strahl_grad", 0.0))
	return out


func _add_kind(kind: String, root: Node3D) -> void:
	var parts := {"fuss": &"bases", "buegel": &"yokes", "kopf": &"heads", "linse": &"lenses"}
	for part: String in parts:
		var node := GlbMeta.find_part(root, "_" + part) as MeshInstance3D
		if node == null:
			continue
		var lens := part == "linse"
		var instance := _hang(node.mesh, lens, kind + "_" + part)
		if lens:
			var mat := ShaderMaterial.new()
			mat.shader = LENS
			mat.set_shader_parameter(&"fields", FIELDS.get(kind, 1))
			instance.material_override = mat
		if part == "fuss":
			_fixed.append([kind, instance.multimesh])
			_fill(instance.multimesh, _show.call(&"bases", kind))
		else:
			_moving.append([parts[part], kind, instance.multimesh])


func _add_light_meshes() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 1.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 20
	cone.rings = 0
	cone.cap_top = false
	cone.cap_bottom = false
	_moving.append([&"cones", "", _glow(cone, CONE, "Kegel").multimesh])
	var ribbon := QuadMesh.new()
	ribbon.size = Vector2(2.0, 1.0)
	_moving.append([&"lasers", "", _glow(ribbon, LASER, "Laser").multimesh])
	var disc := PlaneMesh.new()
	disc.size = Vector2(2.0, 2.0)
	_spots = _glow(disc, SPOT, "Flecken")
	_moving.append([&"spots", "", _spots.multimesh])


func _glow(mesh: Mesh, shader: Shader, label: String) -> MultiMeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var instance := _hang(mesh, true, label)
	instance.material_override = mat
	return instance


func _hang(mesh: Mesh, lit: bool, label: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = lit
	mm.use_custom_data = lit
	mm.mesh = mesh
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = mm
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


static func _fill(mm: MultiMesh, buffer: PackedFloat32Array) -> void:
	var count := buffer.size() / (20 if mm.use_colors else 12)
	if mm.instance_count != count:
		mm.instance_count = count
	if count > 0:
		mm.buffer = buffer


## Shows the moment [param pos_ms] of the track [param title] ("" = lamps off); returns the
## scene. [param gentle]: no flashes.
func show_moment(title: String, pos_ms: int, gentle: bool, quality: int) -> String:
	var scene := str(_show.call(&"tick", title, pos_ms, gentle))
	_spots.visible = quality > 0
	if _show.call(&"lowered") != _lowered:
		_lowered = _show.call(&"lowered")
		for f: Array in _fixed:
			_fill(f[1], _show.call(&"bases", f[0]))
	for m: Array in _moving:
		if m[0] == &"spots" and quality == 0:
			continue
		var kind: String = m[1]
		_fill(m[2], _show.call(m[0]) if kind.is_empty() else _show.call(m[0], kind))
	_show_lights(LIGHTS[clampi(quality, 0, LIGHTS.size() - 1)])
	_show_walls(title, pos_ms, gentle)
	for ball: DiscoBall in _balls:
		ball.turn(pos_ms)
	return scene


## Overrides the automatic show (JSON, native/rust/src/show/desk.rs); "" ends that.
func set_desk(wish: String) -> void:
	_show.call(&"set_desk", wish)


## How far the trusses are lowered (0..1); [method can_lower]: whether they can be.
func lowered() -> float:
	return _lowered


func can_lower() -> bool:
	return _show.call(&"can_lower")


func _show_walls(title: String, pos_ms: int, gentle: bool) -> void:
	var now := Time.get_ticks_msec()
	var delta := (now - _last_ms) / 1000.0 if _last_ms > 0 else 1.0
	_last_ms = now
	if _walls.is_empty():
		return
	var numbers: PackedFloat32Array = _show.call(
		&"screen", title, pos_ms, gentle, LedWall.PICTURES.size()
	)
	for wall: LedWall in _walls:
		wall.show_now(numbers, minf(delta, 0.1))


func _show_lights(most: int) -> void:
	var list: PackedFloat32Array = _show.call(&"lights")
	var count := mini(list.size() / 7, most)
	while _lights.size() < count:
		var light := OmniLight3D.new()
		light.omni_range = LIGHT_REACH
		light.shadow_enabled = false
		add_child(light)
		_lights.append(light)
	for i: int in _lights.size():
		var k := i * 7
		var light := _lights[i]
		light.visible = i < count and list[k + 6] > 0.01
		if light.visible:
			light.position = Vector3(list[k], list[k + 1], list[k + 2])
			light.light_color = Color(list[k + 3], list[k + 4], list[k + 5]).linear_to_srgb()
			light.light_energy = list[k + 6] * LIGHT_ENERGY
