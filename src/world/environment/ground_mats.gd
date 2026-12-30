class_name GroundMats
extends RefCounted
## Materials of the flat surroundings ([WorldGround]): plain ones and those with holes over deep
## city water and over the waters of the map ([GroundCut]).

const HOLE_SHADER := preload("res://src/world/environment/ground_hole.gdshader")

## Mask of the deep city water ([method CityBed.mask]).
var holes := {}

var _cutting: Array[ShaderMaterial] = []
var _bed: ShaderMaterial


## Forgets the materials with holes that are not in [param used].
func keep(used: Array[Material]) -> void:
	_cutting = _cutting.filter(func(mat: ShaderMaterial) -> bool: return used.has(mat))


## Ground with holes over deep city water and the beds of map waters.
func ground(color: Color) -> Material:
	var mat := _hole(color)
	if not holes.is_empty():
		mat.set_shader_parameter(&"deep", holes["texture"])
		mat.set_shader_parameter(&"mask_origin", holes["origin"])
		mat.set_shader_parameter(&"mask_size", holes["size"])
	_cutting.append(mat)
	show_mask(GroundCut.current)
	return mat


## Bed of the city water, open where the map has a sea with a bed of its own.
func bed(color: Color) -> Material:
	_bed = _hole(color)
	show_mask(GroundCut.current)
	return _bed


## Holes over the map waters of [param mask] ([method GroundCut.mask]).
func show_mask(mask: Dictionary) -> void:
	for mat: ShaderMaterial in _cutting:
		_show(mat, mask.get("texture"), mask)
	if _bed != null:
		_show(_bed, mask.get("sea"), mask.get("sea_box", {}))


static func _hole(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HOLE_SHADER
	mat.set_shader_parameter(&"color", color)
	return mat


static func _show(mat: ShaderMaterial, texture: Variant, box: Dictionary) -> void:
	mat.set_shader_parameter(&"map_deep", texture)
	mat.set_shader_parameter(&"map_origin", box.get("origin", Vector2.ZERO))
	mat.set_shader_parameter(&"map_size", box.get("size", Vector2.ZERO))


static func flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	return mat
