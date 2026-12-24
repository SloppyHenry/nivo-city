class_name GlbFlattener
extends RefCounted
## Flattens GLB instances into one ArrayMesh: all
## MeshInstance3D below [root], with transforms relative to [root],
## one surface per material (materials are kept). Parts whose name (or an ancestor's) ends with an
## entry of [skip_parts] stay out: they become MultiMeshes. Pure, also outside the tree.


## Merges all mesh parts below [root] into one ArrayMesh.
## With [merge_plain] all non-emissive materials end up in one
## shared surface with vertex colors (fewer draw calls), except [SurfaceRelief] pictures;
## emissive materials keep their own surface.
## Language-tagged lettering meshes (`extras.teil == "schrift"`) are filtered to [param language].
static func flatten(
	root: Node3D, skip_parts: PackedStringArray, merge_plain := false, language: String = ""
) -> ArrayMesh:
	var lang: String = AssetLanguage.resolve(root, language)
	var buckets := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if _skipped(mi, root, skip_parts) or AssetLanguage.is_other_language(mi, root, lang):
			continue
		var rel := _relative(mi, root)
		_merge_mesh(buckets, mi, rel, merge_plain)
	return _mesh_of(buckets)


## One surface per bucket.
static func _mesh_of(buckets: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key: Variant in buckets.keys():
		var bucket: Dictionary = buckets[key]
		var arrays: Array = bucket["arrays"]
		_trim_empty(arrays)
		if key is Material:
			arrays = SurfaceRelief.with_tangents(arrays, key as Material)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if key is StringName and key == &"__plain__":
			mesh.surface_set_material(mesh.get_surface_count() - 1, plain_material())
		elif key is Material:
			mesh.surface_set_material(mesh.get_surface_count() - 1, key as Material)
	return mesh


## Like [method flatten], but as [[arrays, material], …] without building a mesh;
## [read] holds mesh data copied earlier (mesh -> same layout).
static func surfaces_of(
	root: Node3D, skip_parts: PackedStringArray, read: Dictionary, language: String = ""
) -> Array:
	var lang: String = AssetLanguage.resolve(root, language)
	var buckets := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if (
			not _skipped(mi, root, skip_parts)
			and not AssetLanguage.is_other_language(mi, root, lang)
		):
			_merge_mesh(buckets, mi, _relative(mi, root), false, read)
	var out := []
	for key: Variant in buckets.keys():
		var arrays: Array = buckets[key]["arrays"]
		_trim_empty(arrays)
		out.append([arrays, key as Material if key is Material else null])
	return out


## Like [method flatten], but only parts whose name (or an ancestor's)
## ends with [suffix] – e.g. the coarse `_fern` mesh of the far stage.
## With [param language], lettering of other languages is skipped as in [method flatten].
static func flatten_suffix(
	root: Node3D, suffix: String, merge_plain := false, language: String = ""
) -> ArrayMesh:
	var lang: String = AssetLanguage.resolve(root, language) if not language.is_empty() else ""
	var buckets := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not _skipped(mi, root, [suffix]):
			continue
		if not lang.is_empty() and AssetLanguage.is_other_language(mi, root, lang):
			continue
		_merge_mesh(buckets, mi, _relative(mi, root), merge_plain)
	return _mesh_of(buckets)


## Like [method flatten], but flexible parts (name ends with _gras/_bluehen/
## _laub/_krone/_lichter, see PlantMaterial) get a wind ShaderMaterial per
## source material – for plant MultiMeshes.
static func flatten_plant(root: Node3D, skip_parts: PackedStringArray) -> ArrayMesh:
	var buckets := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if _skipped(mi, root, skip_parts):
			continue
		_merge_plant(buckets, mi, _relative(mi, root))
	var mesh := ArrayMesh.new()
	for key: Variant in buckets.keys():
		var bucket: Dictionary = buckets[key]
		var arrays: Array = bucket["arrays"]
		_trim_empty(arrays)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var out_mat: Material = bucket["material"]
		if out_mat != null:
			mesh.surface_set_material(mesh.get_surface_count() - 1, out_mat)
	return mesh


## Flexible parts go into a wind bucket, rigid ones into the material bucket as before.
static func _merge_plant(buckets: Dictionary, mi: MeshInstance3D, rel: Transform3D) -> void:
	var factor: float = PlantMaterial.factor_for(mi.name)
	var mesh := mi.mesh
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var material: Material = mesh.surface_get_material(s)
		if material == null:
			material = mi.material_override
		var key: Variant = material if material != null else &"__kein_material__"
		var out_mat: Material = material
		if factor >= 0.0 and material != null:
			var extras: Dictionary = mi.get_meta("extras", {}) as Dictionary
			if mi.name.ends_with("_lichter") and mi.get_parent() is MeshInstance3D:
				extras = (mi.get_parent() as MeshInstance3D).get_meta("extras", {}) as Dictionary
			var height: float = float(
				extras.get("biege_hoehe_m", PlantMaterial.DEFAULT_BEND_HEIGHT)
			)
			var stiff: float = float(extras.get("steifheit", 1.0))
			key = "wind_%d_%.2f" % [material.get_instance_id(), factor]
			out_mat = PlantMaterial.material_for(material, height, stiff, factor)
		if not buckets.has(key):
			buckets[key] = {"arrays": _empty_arrays(), "material": out_mat}
		_append_surface(buckets[key], arrays, rel)


## Shared material for the merged plain surface (lazy singleton).
static var _plain: ShaderMaterial = null


## Shared material for the merged plain surface: vertex color
## as albedo so the GLB colors are kept without a texture; carries the snow.
static func plain_material() -> ShaderMaterial:
	if _plain == null:
		_plain = ShaderMaterial.new()
		_plain.shader = preload("res://assets/shaders/voxel_plain.gdshader")
	return _plain


## Empty optional columns (color, UV) to null: otherwise the array format
## is invalid (column length != vertex count).
static func _trim_empty(arrays: Array) -> void:
	if (
		arrays[Mesh.ARRAY_COLOR] is PackedColorArray
		and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
	):
		arrays[Mesh.ARRAY_COLOR] = null
	if (
		arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array
		and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
	):
		arrays[Mesh.ARRAY_TEX_UV] = null


## The transform of the part whose name ends with [suffix], relative to [root].
static func part_transform(root: Node3D, suffix: String) -> Transform3D:
	var part := GlbMeta.find_part(root, suffix)
	if part == null:
		return Transform3D.IDENTITY
	return _relative(part, root)


## Whether [mi] (or an ancestor up to [root]) ends with a skip entry.
static func _skipped(mi: Node3D, root: Node, skip_parts: PackedStringArray) -> bool:
	var node: Node = mi
	while node != null and node != root:
		for suffix: String in skip_parts:
			if node.name.ends_with(suffix):
				return true
		node = node.get_parent()
	return false


## Local transform of [node] relative to [root] (chain of local transforms).
static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var rel := node.transform
	var n: Node = node.get_parent()
	while n != null and n != root:
		rel = (n as Node3D).transform * rel
		n = n.get_parent()
	return root.transform.affine_inverse() * rel


## Sorts a mesh with all its surfaces into the material buckets.
static func _merge_mesh(
	buckets: Dictionary, mi: MeshInstance3D, rel: Transform3D, merge_plain: bool, read := {}
) -> void:
	var mesh := mi.mesh
	var count := mesh.get_surface_count()
	for s: int in count:
		var arrays: Array = read[mesh][s][0] if read.has(mesh) else mesh.surface_get_arrays(s)
		var material: Material = mesh.surface_get_material(s)
		if material == null:
			material = mi.material_override
		var key: Variant = material if material != null else &"__kein_material__"
		var fill := Color(-1.0, -1.0, -1.0, -1.0)
		var solid := material is StandardMaterial3D and not PropModels.is_clear_glass(material)
		solid = solid and not SurfaceRelief.is_tiled(material)
		if merge_plain and solid and not (material as StandardMaterial3D).emission_enabled:
			key = &"__plain__"
			fill = material.albedo_color
		if not buckets.has(key):
			buckets[key] = {"arrays": _empty_arrays(), "offset": 0}
		var bucket: Dictionary = buckets[key]
		_append_surface(bucket, arrays, rel, fill)


## Leere ArrayMesh-Struktur (Position/Normal/UV/Farbe/Index).
static func _empty_arrays() -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays


## Appends a surface transformed by [rel] to the bucket; [fill]
## with negative alpha colors every vertex (merged plain surface).
static func _append_surface(
	bucket: Dictionary, arrays: Array, rel: Transform3D, fill := Color(-1.0, -1.0, -1.0, -1.0)
) -> void:
	var out: Array = bucket["arrays"]
	var offset: int = out[Mesh.ARRAY_VERTEX].size()
	var verts := _packed3(arrays, Mesh.ARRAY_VERTEX)
	var normals := _packed3(arrays, Mesh.ARRAY_NORMAL)
	var uvs := _packed2(arrays, Mesh.ARRAY_TEX_UV)
	var colors := _packed_color(arrays, Mesh.ARRAY_COLOR)
	var indices := _packed_i32(arrays, Mesh.ARRAY_INDEX)
	out[Mesh.ARRAY_VERTEX].append_array(rel * verts)
	out[Mesh.ARRAY_NORMAL].append_array(_turned(normals, rel.basis, verts.size()))
	_pad(out, offset, not uvs.is_empty(), fill.a >= 0.0 or not colors.is_empty())
	out[Mesh.ARRAY_TEX_UV].append_array(uvs)
	if fill.a >= 0.0:
		var tint := PackedColorArray()
		tint.resize(verts.size())
		tint.fill(fill)
		out[Mesh.ARRAY_COLOR].append_array(tint)
	else:
		out[Mesh.ARRAY_COLOR].append_array(colors)
	var uv: bool = not out[Mesh.ARRAY_TEX_UV].is_empty()
	_pad(out, offset + verts.size(), uv, not out[Mesh.ARRAY_COLOR].is_empty())
	if indices.is_empty():
		for i: int in verts.size():
			out[Mesh.ARRAY_INDEX].append(offset + i)
	elif offset == 0:
		out[Mesh.ARRAY_INDEX].append_array(indices)
	else:
		for i: int in indices:
			out[Mesh.ARRAY_INDEX].append(offset + i)


## Normals of a part turned by [param basis]; without any, [param count] times up.
static func _turned(normals: PackedVector3Array, basis: Basis, count: int) -> PackedVector3Array:
	var out := normals
	if normals.is_empty():
		out.resize(count)
		out.fill(Vector3.UP)
		return out
	if basis.is_equal_approx(Basis.IDENTITY):
		return out
	out = Transform3D(basis.inverse().transposed(), Vector3.ZERO) * normals
	if not basis.is_conformal() or not is_equal_approx(basis.x.length_squared(), 1.0):
		for i: int in out.size():
			out[i] = out[i].normalized()
	return out


## Surfaces of one bucket may differ in their columns: fills [param uv] and [param color]
## with defaults up to [param count] vertices, else the engine rejects the whole surface.
static func _pad(out: Array, count: int, uv: bool, color: bool) -> void:
	if uv and out[Mesh.ARRAY_TEX_UV].size() < count:
		out[Mesh.ARRAY_TEX_UV].resize(count)
	while color and out[Mesh.ARRAY_COLOR].size() < count:
		out[Mesh.ARRAY_COLOR].append(Color.WHITE)


## A typed array column; a missing column counts as empty.
static func _packed3(arrays: Array, slot: int) -> PackedVector3Array:
	var v: Variant = arrays[slot]
	return v if v is PackedVector3Array else PackedVector3Array()


static func _packed2(arrays: Array, slot: int) -> PackedVector2Array:
	var v: Variant = arrays[slot]
	return v if v is PackedVector2Array else PackedVector2Array()


static func _packed_color(arrays: Array, slot: int) -> PackedColorArray:
	var v: Variant = arrays[slot]
	return v if v is PackedColorArray else PackedColorArray()


static func _packed_i32(arrays: Array, slot: int) -> PackedInt32Array:
	var v: Variant = arrays[slot]
	return v if v is PackedInt32Array else PackedInt32Array()
