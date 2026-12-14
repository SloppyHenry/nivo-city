extends "res://tests/test_case.gd"
## Tests for AssetLanguage, language filtering in GlbFlattener, cache keys
## in BuildingMeshCache and localized procedural neon signs in GraphSignPlanner.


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


## GraphSignPlanner uses language-specific texts while keeping RNG state identical.
func test_sign_planner_language_and_rng_parity() -> void:
	var graph := TestRealCity.graph()
	var buildings := TestRealCity.placements()
	var rng_de := RandomNumberGenerator.new()
	rng_de.seed = 42
	var specs_de := GraphSignPlanner.plan(graph, buildings, rng_de, "de")
	var rng_en := RandomNumberGenerator.new()
	rng_en.seed = 42
	var specs_en := GraphSignPlanner.plan(graph, buildings, rng_en, "en")
	assert_eq(specs_de.size(), specs_en.size(), "gleiche Anzahl Schilder")
	assert_eq(rng_de.state, rng_en.state, "RNG-Zustand bleibt je Sprache gleich")
	var de_shop := GraphSignPlanner.shop_texts("de")
	var de_vert := GraphSignPlanner.vertical_texts("de")
	var en_shop := GraphSignPlanner.shop_texts("en")
	var en_vert := GraphSignPlanner.vertical_texts("en")
	var differed := false
	for i: int in specs_de.size():
		if specs_de[i].kind == SignSpec.Kind.SHOP:
			assert_true(de_shop.has(specs_de[i].text), "DE-Shop-Text")
			assert_true(en_shop.has(specs_en[i].text), "EN-Shop-Text")
		else:
			assert_true(de_vert.has(specs_de[i].text), "DE-Vertikal-Text")
			assert_true(en_vert.has(specs_en[i].text), "EN-Vertikal-Text")
		if specs_de[i].text != specs_en[i].text:
			differed = true
	assert_true(differed, "DE und EN erzeugen unterschiedliche Schildtexte")
