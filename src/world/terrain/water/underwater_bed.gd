class_name UnderwaterBed
extends Node3D
## Stones, swaying water plants and a few city finds on the ground around the camera
## ([UnderwaterScatter]); rebuilt only when the camera has moved a few metres.

const RADIUS := 24.0
const REBUILD_STEP := 4.0
const STONES: Array[String] = [
	"res://assets/models/gras/fels_klein_s0.glb", "res://assets/models/gras/fels_mittel_s0.glb"
]
const PLANT := "res://assets/models/gras/schilf_mittel_s0.glb"
const LOW_PLANT := "res://assets/models/gras/schilf_klein_s0.glb"
const SWAY: Shader = preload("res://src/world/terrain/water/underwater_plant.gdshader")

var _sets := {}
var _center := Vector2(INF, INF)
var _full := true

## Share of plant clumps and fish that glow; the rest stays calm so these stand out.
const GLOW_SHARE := 0.15


func _ready() -> void:
	_sets[UnderwaterScatter.Kind.STONE] = _make(_mesh_of(STONES[0]), null)
	_sets[UnderwaterScatter.Kind.PLANT] = _make(_mesh_of(PLANT), _plant_material(false))
	_sets[UnderwaterScatter.Kind.LOW_PLANT] = _make(_mesh_of(LOW_PLANT), _plant_material(true))
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.5, 0.6)
	var find := StandardMaterial3D.new()
	find.albedo_color = NeonPalette.STONE
	find.roughness = 0.6
	find.metallic = 0.5
	box.material = find
	_sets[UnderwaterScatter.Kind.FIND] = _make(box, null)


func follow(cam_pos: Vector3) -> void:
	var c := Vector2(cam_pos.x, cam_pos.z)
	var full := UnderwaterHaze.full_quality()
	if c.distance_to(_center) < REBUILD_STEP and full == _full:
		return
	_center = c
	_full = full
	var placed := UnderwaterScatter.place(c, RADIUS, full)
	for kind: int in _sets:
		var mm := (_sets[kind] as MultiMeshInstance3D).multimesh
		var list: Array = placed[kind]
		mm.instance_count = list.size()
		for i: int in list.size():
			mm.set_instance_transform(i, list[i])


func _make(mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(node)
	return node


## Tall blades or a low, broad-leaved kind ([param low]).
func _plant_material(low: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SWAY
	m.set_shader_parameter(&"spread", Vector2(1.5, 0.28) if low else Vector2(0.26, 0.5))
	m.set_shader_parameter(
		&"color", NeonPalette.FOREST.lerp(NeonPalette.WATER_SPARK, 0.45).lightened(0.3)
	)
	m.set_shader_parameter(&"tip", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.35))
	m.set_shader_parameter(&"glow", NeonPalette.NEON_VIOLET if low else NeonPalette.NEON_CYAN)
	m.set_shader_parameter(&"glow_share", GLOW_SHARE)
	return m


static func _mesh_of(path: String) -> Mesh:
	var scene := load(path) as PackedScene
	if scene == null:
		return BoxMesh.new()
	var root := scene.instantiate()
	var mesh: Mesh = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		mesh = (n as MeshInstance3D).mesh
		break
	root.free()
	return mesh if mesh != null else BoxMesh.new()
