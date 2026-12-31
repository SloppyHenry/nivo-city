class_name GrassField
extends MultiMeshInstance3D
## Camera-following grass on real green only (parks, lawns, yards, meadows, planted medians),
## never on paving, streets or in houses: patches ([LawnMesh]) that close to a lawn, dense ones
## close by and plain ones further off, two draw calls, no shadows, wind in the shader. Cars and
## people press it down ([GrassPress]). Where it grows and how tall it is decides Rust
## ([method CityGround.field]); the patches stand on a fixed world grid, so they never slide.

const SHADER: Shader = preload("res://assets/shaders/cozy_voxel_grass.gdshader")
const ALBEDO_TEX := "res://assets/textures/grass/gras_gruen.png"
const EMIT_TEX := "res://assets/textures/grass/gras_gruen_emit.png"

## Radius around the camera (m), recenter threshold (m) and instance cap (a full lawn).
const RADIUS := 26.0
const RECENTER_M := 3.0
## The additional blades close by are gone at this distance from the camera (m).
const DENSE_M := 9.0
## Patches set on the terrain at a time, and how long one frame goes on with it (µs): on slopes
## and at the water a patch costs several times as much as on level ground.
const BATCH := 100
const FRAME_US := 2500
## A camera further above the ground (map editor) would see the round edge of the field.
const HIGH := 16.0
const MAX_INSTANCES := 3900
## Below this the ground is a river bank or sea floor.
const MIN_GROUND_Y := -0.15
## A patch only grows where its rim, this far from its middle (m), is dry as well.
const RIM := LawnMesh.REACH * 1.15
## Middle and rim of a patch: the spots asked for water.
const SPOTS: Array[Vector2] = [
	Vector2.ZERO, Vector2(RIM, 0.0), Vector2(-RIM, 0.0), Vector2(0.0, RIM), Vector2(0.0, -RIM)
]
## Floats per instance in the buffer; the height stands at [constant Y_AT].
const ROW := 12
const Y_AT := 7
## Group of the field for [method keep_out].
const GROUP := &"grass_field"

var road: RoadHeight = null
var _field: RefCounted = null
## Dense patches; this node itself holds those further off.
var _near: MultiMeshInstance3D = null
var _press := GrassPress.new()
## Rebuild under way, spread over frames: patches still to settle, settled ones, its middle.
var _todo := PackedFloat32Array()
var _done := PackedFloat32Array()
var _middle := Vector2.INF
var _last_center := Vector2(INF, INF)
## [member DrawnGround.version] the patches stand on.
var _ground_version := 0
var _ready_mesh := false
## Home someone is in: no grass within its box.
var _home := Transform3D.IDENTITY
var _home_box := AABB()


static func attach(parent: Node, p_road: RoadHeight) -> GrassField:
	var g := GrassField.new()
	g.road = p_road
	parent.add_child(g)
	return g


## [param field]: `CityGroundNative` with everything that is green or in the way; null = none.
func use_field(field: RefCounted) -> void:
	_field = field
	_last_center = Vector2(INF, INF)
	_middle = Vector2.INF


## No grass inside [param box] of the home at [param home]; without a box it grows everywhere.
static func keep_out(tree: SceneTree, home := Transform3D.IDENTITY, box := AABB()) -> void:
	for n: Node in tree.get_nodes_in_group(GROUP):
		var g := n as GrassField
		g._home = home.affine_inverse()
		g._home_box = box
		g.use_field(g._field)


## Does grass grow at [param p] (xz)?
func grows_at(p: Vector2) -> bool:
	return _field == null or int(_field.call(&"grass_at", p)) > 0


func _ready() -> void:
	name = "GrassField"
	add_to_group(GROUP)
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists(CityGround.NATIVE):
		visible = false
		return
	_near = MultiMeshInstance3D.new()
	_near.name = "Nah"
	add_child(_near)
	var mat := _material()
	_setup(self, mat, LawnMesh.FAR)
	_setup(_near, mat, LawnMesh.NEAR)
	_match_ground(mat)
	_press.setup(mat, ClassDB.class_call_static(CityGround.NATIVE, &"press_size"))
	_ready_mesh = true


static func _setup(node: MultiMeshInstance3D, mat: Material, blades: int) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = HIGH
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	node.material_override = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = LawnMesh.build(blades)
	mm.instance_count = MAX_INSTANCES
	mm.visible_instance_count = 0
	node.multimesh = mm


static func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	if ResourceLoader.exists(ALBEDO_TEX):
		mat.set_shader_parameter("albedo_tex", load(ALBEDO_TEX))
	if ResourceLoader.exists(EMIT_TEX):
		mat.set_shader_parameter("emission_tex", load(EMIT_TEX))
	mat.set_shader_parameter("reach", RADIUS)
	mat.set_shader_parameter("dense_reach", DENSE_M)
	return mat


## The colors of the ground, which the blades take on towards the edge of the field.
static func _match_ground(mat: ShaderMaterial) -> void:
	var meadow := TerrainGround.MEANS[0] * TerrainGround.TINTS[0]
	mat.set_shader_parameter("ground_noise", TerrainGround.noise_texture())
	mat.set_shader_parameter("meadow_mean", meadow)
	mat.set_shader_parameter("moon_color", NeonPalette.MOON)
	mat.set_shader_parameter("shade_color", TerrainGround.shade())
	mat.set_shader_parameter("lawn_color", NeonPalette.TREE_LEAF)
	mat.set_shader_parameter("meadow_color", NeonPalette.MEADOW)
	mat.set_shader_parameter("lawn_glow", CityGroundView.LAWN_GLOW)


func _process(delta: float) -> void:
	if not _ready_mesh or road == null or _field == null:
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var at := cam.global_position
	var center := Vector2(at.x, at.z)
	if multimesh.visible_instance_count + _near.multimesh.visible_instance_count > 0:
		_press.update(delta, _field, get_tree(), center, RADIUS, ground_y)
	if _middle != Vector2.INF:
		_advance()
	elif _last_center.distance_to(center) >= RECENTER_M or _ground_version != DrawnGround.version:
		_last_center = center
		_ground_version = DrawnGround.version
		_middle = center
		_todo = _field.call(&"tufts", center, RADIUS, MAX_INSTANCES)
		_done = PackedFloat32Array()


## One frame of the rebuild; the old patches stay until the new ones are complete.
func _advance() -> void:
	var field := road.terrain() as HeightField
	if field != null:
		WaterQuery.follow(field)
	var sloped := field != null or road.terrain() is ConformedHeight
	var water := WaterQuery.has_water()
	if sloped or water:
		var end := Time.get_ticks_usec() + FRAME_US
		while not _todo.is_empty() and Time.get_ticks_usec() < end:
			_done.append_array(_settled(_todo.slice(0, BATCH * ROW), water))
			_todo = _todo.slice(BATCH * ROW)
		if not _todo.is_empty():
			return
	else:
		_done = _todo
	_show(_done, _middle)
	_middle = Vector2.INF


## Fills both MultiMeshes with [param rows] around [param center].
func _show(rows: PackedFloat32Array, center: Vector2) -> void:
	if _home_box.has_volume():
		rows = outside(rows, _home, _home_box)
	# The visibility range counts from the middle of this box, so it moves along.
	var y := ground_y(center)
	var middle := Vector3(center.x, 0.0 if is_nan(y) else y, center.y)
	var box := AABB(middle - Vector3.ONE * RADIUS, Vector3.ONE * RADIUS * 2.0)
	var mat := material_override as ShaderMaterial
	mat.set_shader_parameter("on_terrain", 1.0 if road.terrain() is HeightField else 0.0)
	for node: MultiMeshInstance3D in [self, _near]:
		var part: PackedFloat32Array = ClassDB.class_call_static(
			CityGround.NATIVE, &"part", rows, center, DENSE_M + RECENTER_M, node == _near
		)
		node.multimesh.visible_instance_count = part.size() / ROW
		part.resize(MAX_INSTANCES * ROW)
		node.multimesh.buffer = part
		node.custom_aabb = box


## Height of the ground at [param p] (xz) as it is drawn; NAN without any.
func ground_y(p: Vector2) -> float:
	var y := DrawnGround.height_at(p.x, p.y)
	return road.ground_at(p.x, p.y) if is_nan(y) else y


## [param rows] without the patches that reach into [param box]; [param into]: world to box.
static func outside(rows: PackedFloat32Array, into: Transform3D, box: AABB) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var wide := box.grow(LawnMesh.REACH)
	for i: int in range(0, rows.size(), ROW):
		if not wide.has_point(into * Vector3(rows[i + 3], rows[i + Y_AT], rows[i + 11])):
			out.append_array(rows.slice(i, i + ROW))
	return out


## [param rows] lifted onto the terrain and laid along it ([GrassSlope]), without the tufts in water or
## on a quay. On an editor map the ground is the drawn one, with cuts and embankments of the streets
## ([DrawnGround]), river beds and walls ([WaterQuery] knows it).
func _settled(rows: PackedFloat32Array, water: bool) -> PackedFloat32Array:
	var laid := GrassSlope.scatter(rows, _field)
	rows = laid[0]
	var planes: PackedVector3Array = laid[1]
	var wet := _water_at(rows) if water else PackedFloat32Array()
	var drawn := water and road.terrain() is HeightField
	var port := (road.terrain() as HeightField).waters.harbours if drawn else HarbourBasins.new()
	var out := PackedFloat32Array()
	for i: int in rows.size() / ROW:
		var at := i * SPOTS.size() * WaterQuery.STRIDE
		if water and _is_wet(wet, at):
			continue
		if port.paved(Vector2(rows[i * ROW + 3], rows[i * ROW + 11])):
			continue
		var y := planes[i].z
		if is_nan(y):
			y = wet[at + 1] if drawn else road.ground_at(rows[i * ROW + 3], rows[i * ROW + 11])
		if is_nan(y) or y < MIN_GROUND_Y:
			continue
		rows[i * ROW + Y_AT] += y
		if planes[i].x != 0.0 or planes[i].y != 0.0:
			GrassSlope.lay(rows, i * ROW, Vector2(planes[i].x, planes[i].y))
		out.append_array(rows.slice(i * ROW, (i + 1) * ROW))
	return out


## Water samples at all [constant SPOTS] of every patch in [param rows].
static func _water_at(rows: PackedFloat32Array) -> PackedFloat32Array:
	var spots := PackedVector2Array()
	for i: int in range(0, rows.size(), ROW):
		for off: Vector2 in SPOTS:
			spots.append(Vector2(rows[i + 3], rows[i + 11]) + off)
	return WaterQuery.at_many(spots)


## Is any spot of the patch whose samples start at [param at] in the water?
static func _is_wet(samples: PackedFloat32Array, at: int) -> bool:
	for k: int in SPOTS.size():
		if samples[at + k * WaterQuery.STRIDE + 2] > 0.0:
			return true
	return false
