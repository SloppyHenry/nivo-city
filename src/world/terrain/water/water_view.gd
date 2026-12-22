class_name WaterView
extends Node3D
## Visible rivers and lakes of a [HeightField]: one mesh per body with the water shader and
## the ground mist ([WaterMist]) over it. Rebuilds whenever the field's [WaterSet] changes.

const SHADER: Shader = preload("res://src/world/terrain/water/water.gdshader")

var field: HeightField
## Number of bodies shown.
var body_count := 0
## Structures and falls ([WorksView]), rebuilt with the bodies.
var works_view: WorksView

var _seen: WaterSet
var _seen_version := -1
var _mat_river := ShaderMaterial.new()
var _mat_lake := ShaderMaterial.new()


func _ready() -> void:
	name = "Gewaesser"
	for m: ShaderMaterial in [_mat_river, _mat_lake]:
		m.shader = SHADER
		m.set_shader_parameter(&"deep_color", NeonPalette.WATER)
		m.set_shader_parameter(
			&"shallow_color", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.12)
		)
		m.set_shader_parameter(&"spark_color", NeonPalette.WATER_SPARK)
		m.set_shader_parameter(&"glow_color", NeonPalette.WATER_SPARK)
	_mat_lake.set_shader_parameter(&"flow", 0.0)


## Water materials: rivers and lakes (the map editor brightens them).
func materials() -> Array[ShaderMaterial]:
	return [_mat_river, _mat_lake]


func _process(_delta: float) -> void:
	sync()


## Rebuilds if the water bodies changed (edit, undo, load).
func sync() -> void:
	if field == null or (field.waters == _seen and field.waters.version == _seen_version):
		return
	_seen = field.waters
	_seen_version = _seen.version
	rebuild()


func rebuild() -> void:
	for c: Node in get_children():
		c.queue_free()
	body_count = 0
	for r: PackedFloat32Array in field.waters.rivers:
		_add(WaterMesh.river(r), _mat_river)
	for l: Dictionary in field.waters.lakes:
		_add(WaterMesh.lake(field, l), _mat_lake)
	works_view = WorksView.new()
	add_child(works_view)
	works_view.rebuild(field, _mat_lake)


func _add(arrays: Array, mat: ShaderMaterial) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	inst.add_child(WaterMist.create(WaterMesh.triangles(arrays)))
	body_count += 1
