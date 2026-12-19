extends "res://tests/test_case.gd"
## Tests rund um asset (zusammengelegt aus 2 Dateien).

# --- asset_language ------------------------------------------------
# Tests for AssetLanguage, language filtering in GlbFlattener, and cache keys
# in BuildingMeshCache.


## Builds a synthetic GLB node tree with body, neutral lettering and DE/EN lettering.
func _make_multilingual_root() -> Node3D:
	var root := Node3D.new()
	var gltf_root := Node3D.new()
	gltf_root.name = "buergeramt"
	gltf_root.set_meta(&"extras", {"sprachen": '["de", "en"]'})
	root.add_child(gltf_root)
	gltf_root.add_child(_box_node("buergeramt_koerper", 1.0, {}, Vector3.ZERO))
	gltf_root.add_child(_box_node("buergeramt_schrift", 0.2, {}, Vector3.ZERO))
	gltf_root.add_child(
		_box_node(
			"buergeramt_schrift_de", 0.3, {"teil": "schrift", "sprache": "de"}, Vector3(10, 0, 0)
		)
	)
	gltf_root.add_child(
		_box_node(
			"buergeramt_schrift_en", 0.4, {"teil": "schrift", "sprache": "en"}, Vector3(-10, 0, 0)
		)
	)
	return root


func _box_node(node_name: String, size: float, extras: Dictionary, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.position = pos
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	mi.mesh = mesh
	if not extras.is_empty():
		mi.set_meta(&"extras", extras)
	return mi


func _vertex_count(mesh: ArrayMesh) -> int:
	var total := 0
	for s: int in mesh.get_surface_count():
		total += (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return total


## Root extra "sprachen" is parsed and resolved with fallback to default or first entry.
func test_resolve_language_with_fallback() -> void:
	var root := _make_multilingual_root()
	assert_eq(AssetLanguage.supported(root), PackedStringArray(["de", "en"]))
	assert_eq(AssetLanguage.resolve(root, "de"), "de")
	assert_eq(AssetLanguage.resolve(root, "en"), "en")
	assert_eq(AssetLanguage.resolve(root, "fr"), "de", "unbekannte Sprache -> Standard")
	root.free()
	var en_only := Node3D.new()
	en_only.set_meta(&"extras", {"sprachen": '["en", "es"]'})
	assert_eq(AssetLanguage.resolve(en_only, "fr"), "en", "ohne Standard -> erste Sprache")
	en_only.free()


## GlbFlattener keeps body + neutral lettering + only the requested language mesh.
func test_flatten_filters_language_meshes() -> void:
	var root := _make_multilingual_root()
	var single_box_verts := 24
	var mesh_de := GlbFlattener.flatten(root, PackedStringArray(), false, "de")
	var mesh_en := GlbFlattener.flatten(root, PackedStringArray(), false, "en")
	var mesh_fr := GlbFlattener.flatten(root, PackedStringArray(), false, "fr")
	# Body + neutral lettering + 1 language mesh = 3 boxes (not 4).
	assert_eq(_vertex_count(mesh_de), single_box_verts * 3, "DE: Körper + neutral + DE")
	assert_eq(_vertex_count(mesh_en), single_box_verts * 3, "EN: Körper + neutral + EN")
	assert_eq(_vertex_count(mesh_fr), single_box_verts * 3, "FR-Fallback: Körper + neutral + DE")
	assert_true(mesh_de.get_aabb().end.x > 5.0 and mesh_de.get_aabb().position.x > -5.0, "DE-Mesh")
	assert_true(mesh_en.get_aabb().position.x < -5.0 and mesh_en.get_aabb().end.x < 5.0, "EN-Mesh")
	assert_true(mesh_fr.get_aabb().end.x > 5.0 and mesh_fr.get_aabb().position.x > -5.0, "FR->DE")
	var surfaces_en := GlbFlattener.surfaces_of(root, PackedStringArray(), {}, "en")
	var surf_verts := 0
	for entry: Array in surfaces_en:
		surf_verts += (entry[0][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	assert_eq(surf_verts, single_box_verts * 3, "surfaces_of filtert ebenfalls nach Sprache")
	root.free()


## BuildingMeshCache creates distinct cache paths per language.
func test_mesh_cache_path_includes_language() -> void:
	var glb := "res://assets/models/aemter/buergeramt.glb"
	var p_de := BuildingMeshCache._path(glb, "de")
	var p_en := BuildingMeshCache._path(glb, "en")
	assert_true(p_de != p_en, "Cache-Pfad unterscheidet DE und EN")


# --- asset_theme ---------------------------------------------------
# Tests for AssetTheme/AssetSchemes: a scheme recolors the role materials,
# the material per (material, color) is shared, "original" resets,
# apply_seeded is stable per seed.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const NEON_MAT := "vx_neon_22e7ff"


## 7 building + 6 season schemes; "original" is empty.
func test_scheme_counts() -> void:
	assert_eq(AssetSchemes.BUILDING_SCHEMES.size(), 7, "7 Gebäudeschemata")
	assert_eq(AssetSchemes.SEASON_SCHEMES.size(), 6, "6 Saisonschemata")
	assert_eq(AssetSchemes.by_name("original").size(), 0, "original = leer")
	assert_eq(AssetSchemes.by_name("gibts_nicht").size(), 0, "unbekannt = leer")


## cyberpink recolors the neon_akzent role (vx_neon_22e7ff) to NEON_CYAN.
func test_apply_tints_role() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	AssetTheme.apply(inst, AssetSchemes.by_name("cyberpink"))
	var override := _override_of(inst, NEON_MAT)
	assert_true(override != null, "Override gesetzt")
	var bm := override as BaseMaterial3D
	assert_almost_eq(bm.albedo_color.r, NeonPalette.NEON_CYAN.r, 0.001, "Neonfarbe r")
	assert_almost_eq(bm.albedo_color.g, NeonPalette.NEON_CYAN.g, 0.001, "Neonfarbe g")
	inst.free()


## Same scheme on two instances: the same material object (shared cache).
func test_same_material_shared() -> void:
	var a: Node3D = load(AMPEL).instantiate()
	var b: Node3D = load(AMPEL).instantiate()
	var scheme := AssetSchemes.by_name("gold")
	AssetTheme.apply(a, scheme)
	AssetTheme.apply(b, scheme)
	assert_true(_override_of(a, NEON_MAT) == _override_of(b, NEON_MAT), "geteiltes Material")
	a.free()
	b.free()


## "original" resets the overrides.
func test_original_resets() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	AssetTheme.apply_named(inst, "eisblau")
	assert_true(_override_of(inst, NEON_MAT) != null, "Override nach Schema")
	AssetTheme.apply_named(inst, "original")
	assert_true(_override_of(inst, NEON_MAT) == null, "Override nach original weg")
	inst.free()


## apply_seeded: same seed -> same scheme, name from the list.
func test_apply_seeded_deterministic() -> void:
	var a: Node3D = load(AMPEL).instantiate()
	var b: Node3D = load(AMPEL).instantiate()
	var name_a := AssetTheme.apply_seeded(a, 42)
	var name_b := AssetTheme.apply_seeded(b, 42)
	assert_eq(name_a, name_b, "gleicher seed = gleiches Schema")
	assert_true(AssetSchemes.names().has(name_a), "Name in der Liste")
	a.free()
	b.free()


## The override material of the surface with base material [mat_name]; null if none.
func _override_of(root: Node3D, mat_name: String) -> Material:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base: Material = mi.mesh.surface_get_material(s)
			if base != null and base.resource_name == mat_name:
				return mi.get_surface_override_material(s)
	return null


## flatten_suffix with a language keeps only that language's lettering under `_mitte`.
func test_flatten_suffix_filters_language() -> void:
	var root := Node3D.new()
	var gltf_root := Node3D.new()
	gltf_root.name = "post"
	gltf_root.set_meta(&"extras", {"sprachen": '["de", "en"]'})
	root.add_child(gltf_root)
	var mid := Node3D.new()
	mid.name = "post_mitte"
	gltf_root.add_child(mid)
	mid.add_child(_box_node("post_mitte_koerper", 1.0, {}, Vector3.ZERO))
	mid.add_child(
		_box_node(
			"post_schrift_de_mitte_kopie",
			0.3,
			{"teil": "schrift", "sprache": "de"},
			Vector3(10, 0, 0)
		)
	)
	mid.add_child(
		_box_node(
			"post_schrift_en_mitte_kopie",
			0.4,
			{"teil": "schrift", "sprache": "en"},
			Vector3(-10, 0, 0)
		)
	)
	var all := GlbFlattener.flatten_suffix(root, "_mitte")
	var de := GlbFlattener.flatten_suffix(root, "_mitte", false, "de")
	assert_eq(_vertex_count(de) < _vertex_count(all), true, "eine Sprache fällt weg")
	assert_true(
		de.get_aabb().position.x > -5.0, "englische Schrift nicht in der deutschen Mittelstufe"
	)
	assert_true(de.get_aabb().end.x > 5.0, "deutsche Schrift bleibt")
	root.free()
