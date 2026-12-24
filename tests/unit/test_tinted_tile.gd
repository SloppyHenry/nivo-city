extends "res://tests/test_case.gd"
## Grey tiles in the colour of the furniture: same colour as a plain surface, recolourable, and
## one draw call per tile where houses draw many pieces at once.

const PIECES := {"sofa_3sitzer_grau": 3, "schreibtisch_holz": 5}


func _tiles(node: Node) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if TintedTile.is_tinted(mat) and not out.has(mat):
				out.append(mat)
	return out


func test_a_tile_shows_the_colour_in_its_name() -> void:
	for teil: String in PIECES:
		var node := HomeFurnishing.instantiate_piece(teil)
		var tiles := _tiles(node)
		assert_eq(tiles.size(), PIECES[teil], teil)
		for mat: StandardMaterial3D in tiles:
			var named := Color.from_string(
				TintedTile.plain_name(mat).trim_prefix("vx_"), Color.BLACK
			)
			assert_true(
				_near(TintedTile.color_of(mat), named), "%s: %s" % [teil, mat.resource_name]
			)
			assert_true(mat.vertex_color_use_as_albedo, "shading of the corners is kept")
		node.free()


func test_a_chosen_colour_is_seen_as_chosen() -> void:
	for hex: String in ["#f8f6f2", "#b8583e", "#ffffff"]:
		var node := HomeFurnishing.instantiate_piece("sofa_3sitzer_grau", hex + "|")
		var tiles := _tiles(node)
		assert_true(not tiles.is_empty(), "keeps its cloth")
		for mat: StandardMaterial3D in tiles:
			assert_true(_near(TintedTile.color_of(mat), Color.from_string(hex, Color.BLACK)), hex)
		node.free()


func test_plain_materials_take_the_colour_as_it_is() -> void:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "vx_9c9694"
	assert_eq(TintedTile.plain_name(mat), "vx_9c9694")
	assert_eq(TintedTile.albedo_for(mat, Color.RED), Color.RED)


func test_houses_draw_all_shades_of_a_tile_at_once() -> void:
	for teil: String in PIECES:
		var piece := load(InteriorPiece.path(teil)) as InteriorPiece
		assert_eq(piece.extras.size(), 1, teil)
		var mesh := piece.extras[0]
		var mat := piece.extra_material(0, "") as StandardMaterial3D
		assert_true(SurfaceRelief.is_tiled(mat) and mat.vertex_color_use_as_albedo, "tile, tinted")
		var arrays := mesh.surface_get_arrays(0)
		assert_true(arrays[Mesh.ARRAY_TANGENT] != null, "relief has tangents")
		var shades := {}
		for c: Color in arrays[Mesh.ARRAY_COLOR] as PackedColorArray:
			shades[c.to_html(false)] = true
		assert_true(shades.size() >= PIECES[teil], "shades are in the vertices")


static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.01
