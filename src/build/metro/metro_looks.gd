class_name MetroLooks
extends RefCounted
## Meshes and materials of the subway in the map editor. Stations are the models of the game
## ([MetroKit]) cut open below the ceiling, in one mesh per module.

const SHADER := preload("res://src/build/metro/metro_xray.gdshader")
const VEIL := preload("res://src/build/metro/metro_veil.gdshader")
## Height above the rail top where ceilings begin (m).
const CUT := 4.75

static var _modules: Dictionary[String, ArrayMesh] = {}


## See-through material; [param tint] with alpha colors what is not built yet.
static func xray(tint := Color(0, 0, 0, 0)) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SHADER
	out.set_shader_parameter(&"tint", tint)
	return out


## Darkens the city behind the subway, `show` says how much.
static func veil() -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.name = "Schleier"
	var quad := QuadMesh.new()
	out.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = VEIL
	mat.render_priority = 11
	mat.set_shader_parameter(&"tint", Color(NeonPalette.NIGHT_SKY, 0.72))
	out.material_override = mat
	out.extra_cull_margin = 16384.0
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Flat colored surface that shows through everything, [param order] on top of others.
static func plate(color: Color, order: int = 0) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.albedo_color = color
	out.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	out.cull_mode = BaseMaterial3D.CULL_DISABLED
	out.no_depth_test = true
	out.disable_fog = true
	out.render_priority = order
	return out


## Colors of the tunnel parts in the order of `mesh::Paint`; the last one is the line's.
static func tunnel_colors(line: Color) -> PackedColorArray:
	return PackedColorArray(
		[
			NeonPalette.METAL_DARK,
			NeonPalette.STONE,
			NeonPalette.METAL,
			NeonPalette.MARKING_WHITE,
			NeonPalette.CURB,
			NeonPalette.METAL,
			NeonPalette.WINDOW_WARM,
			line,
		]
	)


## Mesh from the arrays of `MetroNative.tunnel` and `ribbon`.
static func mesh(a: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	if (a[0] as PackedVector3Array).is_empty():
		return out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = a[0]
	arr[Mesh.ARRAY_NORMAL] = a[1]
	arr[Mesh.ARRAY_COLOR] = a[2]
	arr[Mesh.ARRAY_INDEX] = a[3]
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Parts of a station [param length] m long as [mesh, transform]; -z is its heading.
static func parts(length: float, wall: String, color: Color) -> Array[Array]:
	var out: Array[Array] = []
	var n := roundi(length / MetroKit.MODULE)
	for i: int in n:
		var z := (float(i) + 0.5) * MetroKit.MODULE - length * 0.5
		var turn := Basis(Vector3.UP, PI) if i == n - 1 else Basis.IDENTITY
		var kind := "kopf" if i == 0 or i == n - 1 else "mittel"
		out.append([module(kind, wall, color), Transform3D(turn, Vector3(0.0, 0.0, z))])
	return out


static func module(kind: String, wall: String, color: Color) -> ArrayMesh:
	var key := "%s/%s/%s" % [kind, wall, color.to_html()]
	if not _modules.has(key):
		_modules[key] = _open(MetroKit.module(kind, wall, color))
	return _modules[key]


## [param from] without its ceiling and panes as one surface: color per vertex, UV.x = glow.
static func _open(from: ArrayMesh) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var glow := PackedVector2Array()
	for s: int in from.get_surface_count():
		var mat := from.surface_get_material(s) as BaseMaterial3D
		if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arr := from.surface_get_arrays(s)
		var own: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var lit := Vector2(1.0 if mat.emission_enabled else 0.0, 0.0)
		for i: int in _below(arr):
			points.append(own[i])
			normals.append((arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i])
			colors.append(_color(arr, mat, i))
			glow.append(lit)
	var out := ArrayMesh.new()
	if points.is_empty():
		return out
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = points
	all[Mesh.ARRAY_NORMAL] = normals
	all[Mesh.ARRAY_COLOR] = colors
	all[Mesh.ARRAY_TEX_UV] = glow
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return out


static func _color(arr: Array, mat: BaseMaterial3D, i: int) -> Color:
	if mat.emission_enabled:
		return mat.emission
	var painted: Variant = arr[Mesh.ARRAY_COLOR]
	if mat.vertex_color_use_as_albedo and painted is PackedColorArray:
		return (painted as PackedColorArray)[i] * mat.albedo_color
	return mat.albedo_color


## Corners of the triangles that lie below [constant CUT].
static func _below(arr: Array) -> PackedInt32Array:
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var all := PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
		all = arr[Mesh.ARRAY_INDEX]
	else:
		for i: int in pts.size():
			all.append(i)
	var out := PackedInt32Array()
	for i: int in range(0, all.size() - 2, 3):
		if maxf(pts[all[i]].y, maxf(pts[all[i + 1]].y, pts[all[i + 2]].y)) <= CUT:
			out.append_array([all[i], all[i + 1], all[i + 2]])
	return out
