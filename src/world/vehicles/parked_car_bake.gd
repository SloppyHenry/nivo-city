class_name ParkedCarBake
extends RefCounted
## Meshes of parked cars ([ParkedCars]): per type and paint one variant with the paint baked
## into the vertex colour, the lights dark and (near) the wheels in place; many variants are
## merged into one mesh per cell, so a cell is one draw call per distance.

## Glow parts of a parked car keep this much of their colour (lights off).
const DARK_LIGHTS := 0.3
## Paints per type (fixed choice from [constant VehicleParts.BODY_COLORS]).
const PAINTS := 5

## "typ:paint:near|far" -> ArrayMesh.
static var _variants: Dictionary = {}


## The car types that park: AI traffic without buses.
static func types() -> Array[StringName]:
	var out: Array[StringName] = []
	for t: StringName in VehicleModels.AI_TYPES:
		if not BusModels.is_bus(t):
			out.append(t)
	return out


## Paint [param index] (0 .. [constant PAINTS] − 1), the same on every machine.
static func paint(index: int) -> Color:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (index + 1)
	return VehicleParts.paint_of(VehicleParts.random_color(rng))


## One-surface mesh of [param typ] in paint [param index]; null without the model.
static func variant(typ: StringName, index: int, near: bool) -> ArrayMesh:
	var key := "%s:%d:%s" % [typ, index, "n" if near else "f"]
	if _variants.has(key):
		return _variants[key]
	var m := VehicleModels.model(typ)
	if m == null:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, near_or_far(m, near), paint(index), Transform3D.IDENTITY)
	if near and m.wheel != null:
		for i: int in m.rad_pos.size():
			_append(st, m.wheel, Color.BLACK, VehicleWheels.wheel_transform(m, i, 0.0))
	var mesh := st.commit()
	_variants[key] = mesh
	return mesh


static func near_or_far(m: VehicleModels.Model, near: bool) -> ArrayMesh:
	return m.body_near if near or m.body_far == null else m.body_far


## Merges [param parts] (pairs [ArrayMesh, Transform3D]) into one mesh with the body material.
static func merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		st.append_from(p[0] as ArrayMesh, 0, p[1] as Transform3D)
	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, VehicleModels.material(false))
	return mesh


## Appends every surface of [param mesh]: the paint marker (alpha 0) becomes
## [param paint_color], glow parts go dark and plain.
static func _append(st: SurfaceTool, mesh: ArrayMesh, paint_color: Color, xf: Transform3D) -> void:
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var colours := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		var glow := (mesh.surface_get_material(s) as ShaderMaterial) == VehicleModels.material(true)
		for i: int in colours.size():
			var c := colours[i]
			if glow:
				colours[i] = Color(c.r * DARK_LIGHTS, c.g * DARK_LIGHTS, c.b * DARK_LIGHTS, 1.0)
			elif c.a < 0.5:
				colours[i] = Color(paint_color, 1.0)
		arrays[Mesh.ARRAY_COLOR] = colours
		if glow:
			var uvs := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
			uvs.fill(Vector2.ZERO)
			arrays[Mesh.ARRAY_TEX_UV] = uvs
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		st.append_from(one, 0, xf)
