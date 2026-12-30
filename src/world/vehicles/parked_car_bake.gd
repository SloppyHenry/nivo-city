class_name ParkedCarBake
extends RefCounted
## Meshes of parked cars ([ParkedCars]): per type and paint one variant with the paint baked
## into the vertex colour, the lights dark and (near) the wheels in place; many variants are
## merged into one mesh per cell, so a cell is one draw call per distance.

## Glow parts of a parked car keep this much of their colour (lights off).
const DARK_LIGHTS := 0.3
## Paints per type (fixed choice from [constant VehicleParts.BODY_COLORS]).
const PAINTS := 5

## "typ:paint:near|far" -> mesh arrays.
static var _variants: Dictionary = {}


## The next scene parks no cars, or bakes them again (80 MB).
static func forget() -> void:
	_variants.clear()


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


## One surface of [param typ] in paint [param index] as mesh arrays; empty without the model.
static func variant(typ: StringName, index: int, near: bool) -> Array:
	var key := "%s:%d:%s" % [typ, index, "n" if near else "f"]
	if _variants.has(key):
		return _variants[key]
	var m := VehicleModels.model(typ)
	if m == null:
		return []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, near_or_far(m, near), paint(index), Transform3D.IDENTITY)
	if near and m.wheel != null:
		for i: int in m.rad_pos.size():
			_append(st, m.wheel, Color.BLACK, VehicleWheels.wheel_transform(m, i, 0.0))
	_variants[key] = st.commit_to_arrays()
	return _variants[key]


static func near_or_far(m: VehicleModels.Model, near: bool) -> ArrayMesh:
	return m.body_near if near or m.body_far == null else m.body_far


## Merges [param parts] (pairs [mesh arrays, Transform3D]) into one mesh with the body material.
static func merge(parts: Array) -> ArrayMesh:
	return to_mesh(merge_arrays(parts))


static func to_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not arrays.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, VehicleWheels.plain(false))
	return mesh


## The surface of [method merge]. Runs on worker threads.
static func merge_arrays(parts: Array) -> Array:
	if parts.is_empty():
		return []
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for p: Array in parts:
		var from: Array = p[0]
		var at: Transform3D = p[1]
		var base := verts.size()
		verts.append_array(at * (from[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		var turn := Transform3D(at.basis.orthonormalized(), Vector3.ZERO)
		normals.append_array(turn * (from[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		colours.append_array(from[Mesh.ARRAY_COLOR] as PackedColorArray)
		uvs.append_array(from[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		var own: Variant = from[Mesh.ARRAY_INDEX]
		if own is PackedInt32Array:
			for i: int in own as PackedInt32Array:
				index.append(base + i)
		else:
			index.append_array(PackedInt32Array(range(base, verts.size())))
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = index
	return out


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
