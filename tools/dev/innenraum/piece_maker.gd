class_name PieceMaker
extends RefCounted
## Makes an [InteriorPiece] from a furniture GLB: all plain surfaces of the near stage become
## one, the coarse stage another, each with its own coarser index lists.

const ENERGY_SCALE := 4.0
const OTHER_STAGES := "_(mitte|schnee|winter|kollision)(_|\\.|-|$)"


static func make(root: Node3D) -> InteriorPiece:
	var piece := InteriorPiece.new()
	var near := Surface.new()
	var far := Surface.new()
	var own: Dictionary[Material, Surface] = {}
	var tiles: Dictionary[Texture2D, StandardMaterial3D] = {}
	var skip := RegEx.create_from_string(OTHER_STAGES)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or skip.search(String(mi.name)) != null or _is_off(root, mi):
			continue
		var xf := _place(root, mi)
		var is_far := String(mi.name).contains("_fern")
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			var arrays := mi.mesh.surface_get_arrays(s)
			if is_far:
				far.append(arrays, mat as StandardMaterial3D, xf)
			elif _plain(mat):
				near.append(arrays, mat as StandardMaterial3D, xf)
			elif TintedTile.is_tinted(mat):
				var std := mat as StandardMaterial3D
				if not tiles.has(std.albedo_texture):
					tiles[std.albedo_texture] = TintedTile.by_vertex(std)
					own[tiles[std.albedo_texture]] = Surface.new()
				own[tiles[std.albedo_texture]].append(arrays, std, xf, true)
			else:
				if not own.has(mat):
					own[mat] = Surface.new()
				own[mat].append(arrays, null, xf)
	piece.near = near.mesh(null)
	piece.far = far.mesh(null)
	for mat: Material in own:
		piece.extras.append(own[mat].mesh(mat))
	piece.box = _box(piece)
	for n: Node in root.find_children("*", "OmniLight3D", true, false):
		piece.light_at.append(_place(root, n as Node3D).origin)
		piece.light_color.append((n as OmniLight3D).light_color)
		piece.light_power.append((n as OmniLight3D).light_energy)
	piece.triangles = InteriorMesh.triangle_count(piece.near)
	for mesh: ArrayMesh in piece.extras:
		piece.triangles += InteriorMesh.triangle_count(mesh)
	return piece


## Whether [param node] belongs to a part that is off by default (glowing hob, running water):
## "standard_an" false at the part or in the "schaltteile_json" of the model.
static func _is_off(root: Node3D, node: Node) -> bool:
	var raw: Variant = GlbMeta.json_extra(root, &"schaltteile_json")
	var parts: Dictionary = raw if raw is Dictionary else {}
	var at := node
	while at != null and at != root:
		for part: String in parts:
			var is_part := String(at.name) == part or String(at.name).ends_with("_" + part)
			if is_part and (parts[part] as Dictionary).get("standard_an", true) == false:
				return true
		if _extras(at).get("standard_an", true) == false:
			return true
		at = at.get_parent()
	return false


static func _extras(node: Node) -> Dictionary:
	var raw: Variant = node.get_meta(&"extras", {})
	return raw if raw is Dictionary else {}


static func _plain(mat: Material) -> bool:
	var std := mat as StandardMaterial3D
	return (
		std != null
		and std.albedo_texture == null
		and std.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and not std.resource_name.begins_with(InteriorPiece.PICTURE)
	)


## Colour (sRGB) and glow of a vertex.
static func _tone(mat: StandardMaterial3D, vertex: Color) -> Color:
	if mat.emission_enabled:
		return Color(mat.emission, clampf(mat.emission_energy_multiplier / ENERGY_SCALE, 0.0, 1.0))
	var c := TintedTile.color_of(mat).srgb_to_linear()
	if mat.vertex_color_use_as_albedo:
		var v := vertex.srgb_to_linear() if mat.vertex_color_is_srgb else vertex
		c = Color(c.r * v.r, c.g * v.g, c.b * v.b)
	return Color(c.linear_to_srgb(), 0.0)


static func _box(piece: InteriorPiece) -> AABB:
	var out := piece.near.get_aabb() if piece.near != null else AABB()
	for i: int in piece.extras.size():
		var own := piece.extras[i].get_aabb()
		out = own if i == 0 and piece.near == null else out.merge(own)
	return out


static func _place(root: Node3D, node: Node3D) -> Transform3D:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return root.transform * xf if node != root else xf


## Surfaces put together into one.
class Surface:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()

	## Adds the surface [param a]; [param mat] null keeps its colours and UVs as they are,
	## [param tiled] only its UVs.
	func append(a: Array, mat: StandardMaterial3D, xf: Transform3D, tiled: bool = false) -> void:
		var base := verts.size()
		var own: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var has_color: bool = a[Mesh.ARRAY_COLOR] != null
		var has_uv: bool = a[Mesh.ARRAY_TEX_UV] != null
		verts.append_array(xf * own)
		var turn := xf.basis.inverse().transposed()
		for n: Vector3 in a[Mesh.ARRAY_NORMAL] as PackedVector3Array:
			normals.append((turn * n).normalized())
		for i: int in own.size():
			var c: Color = a[Mesh.ARRAY_COLOR][i] if has_color else Color.WHITE
			var uv: Vector2 = a[Mesh.ARRAY_TEX_UV][i] if has_uv else Vector2.ZERO
			colors.append(c if mat == null else PieceMaker._tone(mat, c))
			uvs.append(uv if mat == null or tiled else Vector2(mat.roughness, mat.metallic))
		if a[Mesh.ARRAY_INDEX] == null:
			index.append_array(PackedInt32Array(range(base, base + own.size())))
			return
		for k: int in a[Mesh.ARRAY_INDEX] as PackedInt32Array:
			index.append(base + k)

	## One mesh with coarser index lists; null if nothing was added.
	func mesh(mat: Material) -> ArrayMesh:
		if verts.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		arrays = SurfaceRelief.with_tangents(arrays, mat)
		var tool := ImporterMesh.new()
		tool.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat)
		if index.size() / 3 >= MeshLods.MIN_TRIS:
			tool.generate_lods(MeshLods.MERGE_ANGLE, MeshLods.SPLIT_ANGLE, [])
		return tool.get_mesh()
