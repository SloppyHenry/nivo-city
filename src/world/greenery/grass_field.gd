class_name GrassField
extends MultiMeshInstance3D
## Camera-following grass on real green only (parks, lawns, yards, meadows, planted medians),
## never on paving, streets or in houses: one MultiMeshInstance3D draw call, no shadows, wind in
## the shader. Where it grows and how tall it is decides Rust ([method CityGround.field]); the
## tufts stand on a fixed world grid, so they never slide when moving.

const CLUSTER_GLB := "res://assets/models/gras/gras_cluster_gruen.glb"
const SHADER: Shader = preload("res://assets/shaders/cozy_voxel_grass.gdshader")
const ALBEDO_TEX := "res://assets/textures/grass/gras_gruen.png"
const EMIT_TEX := "res://assets/textures/grass/gras_gruen_emit.png"

## Radius around the camera (m), recenter threshold (m) and instance cap (a full lawn).
const RADIUS := 26.0
const RECENTER_M := 6.0
## A camera further above the ground (map editor) would see the round edge of the field.
const HIGH := 16.0
const MAX_INSTANCES := 3900
## Below this the ground is a river bank or sea floor.
const MIN_GROUND_Y := -0.15
## Floats per instance in the buffer; the height stands at [constant Y_AT].
const ROW := 12
const Y_AT := 7

var road: RoadHeight = null
var _field: RefCounted = null
var _last_center := Vector2(INF, INF)
var _ready_mesh := false


static func attach(parent: Node, p_road: RoadHeight) -> GrassField:
	var g := GrassField.new()
	g.road = p_road
	parent.add_child(g)
	return g


## [param field]: `CityGroundNative` with everything that is green or in the way; null = none.
func use_field(field: RefCounted) -> void:
	_field = field
	_last_center = Vector2(INF, INF)


## Does grass grow at [param p] (xz)?
func grows_at(p: Vector2) -> bool:
	return _field == null or int(_field.call(&"grass_at", p)) > 0


func _ready() -> void:
	name = "GrassField"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = HIGH
	visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_setup_mesh()


func _setup_mesh() -> void:
	if DisplayServer.get_name() == "headless" or not ResourceLoader.exists(CLUSTER_GLB):
		visible = false
		return
	var packed := load(CLUSTER_GLB) as PackedScene
	if packed == null:
		visible = false
		return
	var inst := packed.instantiate() as Node3D
	var mesh: Mesh = null
	for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null:
			mesh = mi.mesh
			break
	inst.free()
	if mesh == null:
		visible = false
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = MAX_INSTANCES
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	if ResourceLoader.exists(ALBEDO_TEX):
		mat.set_shader_parameter("albedo_tex", load(ALBEDO_TEX))
	if ResourceLoader.exists(EMIT_TEX):
		mat.set_shader_parameter("emission_tex", load(EMIT_TEX))
	material_override = mat
	_ready_mesh = true


func _process(_delta: float) -> void:
	if not _ready_mesh or road == null or _field == null:
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var center := Vector2(cam.global_position.x, cam.global_position.z)
	if _last_center.distance_to(center) < RECENTER_M:
		return
	_last_center = center
	_rebuild(center)


## Fills the MultiMesh with the tufts around [param center].
func _rebuild(center: Vector2) -> void:
	var rows: PackedFloat32Array = _field.call(&"tufts", center, RADIUS, MAX_INSTANCES)
	var sloped := road.terrain() is HeightField or road.terrain() is ConformedHeight
	var water := WaterQuery.has_water()
	if sloped or water:
		rows = _settled(rows, water)
	multimesh.visible_instance_count = rows.size() / ROW
	rows.resize(MAX_INSTANCES * ROW)
	multimesh.buffer = rows
	# The visibility range counts from the middle of this box, so it moves along.
	var y := road.ground_at(center.x, center.y)
	var middle := Vector3(center.x, 0.0 if is_nan(y) else y, center.y)
	custom_aabb = AABB(middle - Vector3.ONE * RADIUS, Vector3.ONE * RADIUS * 2.0)


## [param rows] lifted onto the terrain, without the tufts in water.
func _settled(rows: PackedFloat32Array, water: bool) -> PackedFloat32Array:
	var spots := PackedVector2Array()
	for i: int in range(0, rows.size(), ROW):
		spots.append(Vector2(rows[i + 3], rows[i + 11]))
	var wet := WaterQuery.at_many(spots) if water else PackedFloat32Array()
	var out := PackedFloat32Array()
	for i: int in spots.size():
		if water and wet[i * WaterQuery.STRIDE + 2] > 0.0:
			continue
		var y := road.ground_at(spots[i].x, spots[i].y)
		if is_nan(y) or y < MIN_GROUND_Y:
			continue
		var row := rows.slice(i * ROW, (i + 1) * ROW)
		row[Y_AT] += y
		out.append_array(row)
	return out
