class_name GrassField
extends MultiMeshInstance3D
## Lightweight camera-following cozy grass on all green map areas (parks, lawns,
## yards, meadows): one MultiMeshInstance3D draw call, zero shadows, GPU wind sway,
## deterministic world-space grid so tufts never slide when moving.

const CLUSTER_GLB := "res://assets/models/gras/gras_cluster_gruen.glb"
const SHADER: Shader = preload("res://assets/shaders/cozy_voxel_grass.gdshader")
const ALBEDO_TEX := "res://assets/textures/grass/gras_gruen.png"
const EMIT_TEX := "res://assets/textures/grass/gras_gruen_emit.png"

## Radius around the camera (m), grid step (m), recenter threshold (m) and instance cap.
const RADIUS := 32.0
const STEP := 1.25
const RECENTER_M := 6.0
const MAX_INSTANCES := 1400
const MIN_GROUND_Y := -0.15

var road: RoadHeight = null
var walls: FootprintGrid = null
var _last_center := Vector2(INF, INF)
var _ready_mesh := false


static func attach(parent: Node, p_road: RoadHeight, p_walls: FootprintGrid) -> GrassField:
	var g := GrassField.new()
	g.road = p_road
	g.walls = p_walls
	parent.add_child(g)
	return g


func _ready() -> void:
	name = "GrassField"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = RADIUS + 8.0
	visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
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
	if not _ready_mesh or road == null:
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


## Fills the MultiMesh with deterministic grass clusters on all green ground cells.
func _rebuild(center: Vector2) -> void:
	var half := int(ceil(RADIUS / STEP))
	var cx := floori(center.x / STEP)
	var cz := floori(center.y / STEP)
	var r2 := RADIUS * RADIUS
	var count := 0
	for dz: int in range(-half, half + 1):
		for dx: int in range(-half, half + 1):
			if count >= MAX_INSTANCES:
				break
			var gx := cx + dx
			var gz := cz + dz
			var h := _hash(gx, gz)
			var jx := (float(h & 255) / 255.0 - 0.5) * STEP * 0.75
			var jz := (float((h >> 8) & 255) / 255.0 - 0.5) * STEP * 0.75
			var x := (float(gx) + 0.5) * STEP + jx
			var z := (float(gz) + 0.5) * STEP + jz
			var d2 := (x - center.x) * (x - center.x) + (z - center.y) * (z - center.y)
			if d2 > r2:
				continue
			if not is_nan(road.height_at(x, z)):
				continue
			var y := road.ground_at(x, z)
			if is_nan(y) or y < MIN_GROUND_Y:
				continue
			if walls != null and walls.blocks(Vector3(x, y + 0.5, z)):
				continue
			var yaw := float((h >> 16) & 255) / 255.0 * TAU
			var s := 0.9 + float((h >> 24) & 63) / 63.0 * 0.65
			var sy := s * (0.85 + float((h >> 6) & 31) / 31.0 * 0.35)
			var xf := Transform3D(
				Basis(Vector3.UP, yaw).scaled(Vector3(s, sy, s)), Vector3(x, y - 0.02, z)
			)
			multimesh.set_instance_transform(count, xf)
			count += 1
		if count >= MAX_INSTANCES:
			break
	multimesh.visible_instance_count = count


static func _hash(x: int, z: int) -> int:
	var h := (x * 73856093) ^ (z * 19349663)
	h = ((h >> 16) ^ h) * 0x45d9f3b
	return absi((h >> 16) ^ h)
