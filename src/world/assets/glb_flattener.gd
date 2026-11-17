class_name GlbFlattener
extends RefCounted
## Flacht GLB-Instanzen zu einem ArrayMesh zusammen (A0.4): alle
## MeshInstance3D unterhalb von [root], mit Transform relativ zu [root],
## eine Oberfläche je Material (Materialien bleiben erhalten). Teile, deren
## Name (oder der eines Vorfahren) auf einen Eintrag von [skip_parts] endet,
## bleiben draußen — das ist die Brücke zu MultiMesh (eine Instanz je Teil).
## Rein: arbeitet nur mit lokalen Transforms, auch außerhalb des Baums.


## Alle Mesh-Teile unterhalb von [root] zu einem ArrayMesh verschmelzen.
## Mit [merge_plain] landen alle nicht-emissiven Materialien in einer
## gemeinsamen oberfläche mit Vertex-Farbe (weniger Draw Calls, A1.4);
## emissive Materialien behalten ihre eigene Oberfläche.
static func flatten(root: Node3D, skip_parts: PackedStringArray, merge_plain := false) -> ArrayMesh:
	var buckets := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if _skipped(mi, root, skip_parts):
			continue
		var rel := _relative(mi, root)
		_merge_mesh(buckets, mi, rel, merge_plain)
	var mesh := ArrayMesh.new()
	for key: Variant in buckets.keys():
		var bucket: Dictionary = buckets[key]
		var arrays: Array = bucket["arrays"]
		_trim_empty(arrays)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if key is StringName and key == &"__plain__":
			mesh.surface_set_material(mesh.get_surface_count() - 1, plain_material())
		elif key is Material:
			mesh.surface_set_material(mesh.get_surface_count() - 1, key as Material)
	return mesh


## Wie [method flatten], aber nur Teile, deren Name (oder der eines Vorfahren)
## auf [suffix] endet – z. B. das grobe `_fern`-Mesh der Fern-Stufe (B16).
static func flatten_suffix(root: Node3D, suffix: String, merge_plain := false) -> ArrayMesh:
	var buckets := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not _has_suffix(mi, root, suffix):
			continue
		_merge_mesh(buckets, mi, _relative(mi, root), merge_plain)
	var mesh := ArrayMesh.new()
	for key: Variant in buckets.keys():
		var bucket: Dictionary = buckets[key]
		var arrays: Array = bucket["arrays"]
		_trim_empty(arrays)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if key is StringName and key == &"__plain__":
			mesh.surface_set_material(mesh.get_surface_count() - 1, plain_material())
		elif key is Material:
			mesh.surface_set_material(mesh.get_surface_count() - 1, key as Material)
	return mesh


## Wie [method flatten], aber biegsame Teile (Name endet auf _gras/_bluehen/
## _laub/_krone/_lichter, siehe PlantMaterial) bekommen pro Ursprungsmaterial
## ein Wind-ShaderMaterial – für Pflanzen-MultiMeshes (A2.2).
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


## Biegsame Teile in einen Wind-Bucket, starre wie gehabt ins Material-Bucket.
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


## Gemeinsames Material für die gemergte Klartext-Oberfläche (Lazy-Singleton).
static var _plain: StandardMaterial3D = null


## Gemeinsames Material für die gemergte Klartext-Oberfläche: Vertex-Farbe
## als Albedo, damit die GLB-Farben ohne Textur erhalten bleiben.
static func plain_material() -> StandardMaterial3D:
	if _plain == null:
		_plain = StandardMaterial3D.new()
		_plain.vertex_color_use_as_albedo = true
		_plain.roughness = 0.9
	return _plain


## Leere optionale Spalten (Farbe, UV) auf null: sonst ist das Array-Format
## ungültig (Spaltenlänge != Eckpunktzahl).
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


## Der Transform des Teils, dessen Name auf [suffix] endet, relativ zu [root].
static func part_transform(root: Node3D, suffix: String) -> Transform3D:
	var part := GlbMeta.find_part(root, suffix)
	if part == null:
		return Transform3D.IDENTITY
	return _relative(part, root)


## Ob [mi] (oder ein Vorfahr bis [root]) auf einen Skip-Eintrag endet.
static func _skipped(mi: Node3D, root: Node, skip_parts: PackedStringArray) -> bool:
	var node: Node = mi
	while node != null and node != root:
		for suffix: String in skip_parts:
			if node.name.ends_with(suffix):
				return true
		node = node.get_parent()
	return false


## Ob [mi] (oder ein Vorfahr bis [root]) auf [suffix] endet.
static func _has_suffix(mi: Node3D, root: Node, suffix: String) -> bool:
	var node: Node = mi
	while node != null and node != root:
		if node.name.ends_with(suffix):
			return true
		node = node.get_parent()
	return false


## Lokaler Transform von [node] relativ zu [root] (Kette der lokalen Transforms).
static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var rel := node.transform
	var n: Node = node.get_parent()
	while n != null and n != root:
		rel = (n as Node3D).transform * rel
		n = n.get_parent()
	return root.transform.affine_inverse() * rel


## Ein Mesh mit allen Oberflächen in die Material-Buckets einsortieren.
static func _merge_mesh(
	buckets: Dictionary, mi: MeshInstance3D, rel: Transform3D, merge_plain: bool
) -> void:
	var mesh := mi.mesh
	var count := mesh.get_surface_count()
	for s: int in count:
		var arrays := mesh.surface_get_arrays(s)
		var material: Material = mesh.surface_get_material(s)
		if material == null:
			material = mi.material_override
		var key: Variant = material if material != null else &"__kein_material__"
		var fill := Color(-1.0, -1.0, -1.0, -1.0)
		if merge_plain and material is StandardMaterial3D and not material.emission_enabled:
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


## Eine Oberfläche mit [rel] transformiert an den Bucket anhängen; [fill]
## mit negativem Alpha färbt jeden Eckpunkt ein (gemergte Klartext-Surface).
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
	var normal_basis := rel.basis.inverse().transposed()
	for v: Vector3 in verts:
		out[Mesh.ARRAY_VERTEX].append(rel * v)
	if not normals.is_empty():
		for n: Vector3 in normals:
			out[Mesh.ARRAY_NORMAL].append((normal_basis * n).normalized())
	else:
		for _i: int in verts.size():
			out[Mesh.ARRAY_NORMAL].append(Vector3.UP)
	out[Mesh.ARRAY_TEX_UV].append_array(uvs)
	if fill.a >= 0.0:
		for _i: int in verts.size():
			out[Mesh.ARRAY_COLOR].append(fill)
	else:
		out[Mesh.ARRAY_COLOR].append_array(colors)
	if indices.is_empty():
		for i: int in verts.size():
			out[Mesh.ARRAY_INDEX].append(offset + i)
	else:
		for i: int in indices:
			out[Mesh.ARRAY_INDEX].append(offset + i)


## Eine Typed-Array-Spalte, fehlende Spalte als leer.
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
