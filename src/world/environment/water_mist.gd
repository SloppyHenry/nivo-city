class_name WaterMist
extends Node3D
## Thin drifting ground mist over lakes and rivers: a few stacked copies of the
## water triangles with [code]water_mist.gdshader[/code]. Pure decoration,
## casts no shadow.

const SHADER: Shader = preload("res://assets/shaders/water_mist.gdshader")
## Height above the water and opacity per layer (lower layers denser).
const LAYERS: Array[Vector2] = [Vector2(0.35, 0.16), Vector2(0.9, 0.11), Vector2(1.6, 0.07)]


## Builds the layers from the water triangles (world space, at water height); the alpha of
## [param colors] (one per vertex, optional) thins the mist, so it ends softly at the shore.
static func create(
	water: PackedVector3Array, colors: PackedColorArray = PackedColorArray()
) -> WaterMist:
	var mist := WaterMist.new()
	mist.name = "WasserNebel"
	if water.is_empty():
		return mist
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = water
	if colors.size() == water.size():
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mist._add_layers(mesh)
	return mist


## No mist of the city water where a map has a sea of its own ([param mask] of [GroundCut]).
func leave_out(mask: Dictionary) -> void:
	for child: MeshInstance3D in get_children():
		GroundCut.show_sea(child.material_override as ShaderMaterial, mask)


func _add_layers(mesh: Mesh) -> void:
	for i: int in LAYERS.size():
		var inst := MeshInstance3D.new()
		inst.mesh = mesh
		inst.position.y = LAYERS[i].x
		inst.layers = 1 << (CityMirror.WATER_LAYER - 1)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.material_override = _material(LAYERS[i].y, float(i) * 17.3)
		add_child(inst)


static func _material(opacity: float, seed: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"mist_color", NeonPalette.WATER_MIST)
	mat.set_shader_parameter(&"opacity", opacity)
	mat.set_shader_parameter(&"seed", seed)
	return mat
