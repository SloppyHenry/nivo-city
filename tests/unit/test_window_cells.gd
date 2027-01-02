extends "res://tests/test_case.gd"
## Life behind the windows ([WindowCells]): rooms end in the gaps between the panes, near and far
## have the same ones, and televisions run in flats only.

const HOME := "altstadt/haus_hoch_wohnen"


func _panes(key: String) -> Array[Vector3]:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var mesh := GlbFlattener.flatten(root, BuildingAssets.SKIP, true)
	root.free()
	var out: Array[Vector3] = []  # side, from, to
	for i: int in mesh.get_surface_count():
		if not mesh.surface_get_material(i).resource_name.contains(WindowGlow.NAME):
			continue
		var a := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k: int in range(0, index.size(), 3):
			var side := WindowCells.side_of(n[index[k]])
			if side < 0:
				continue
			var at := PackedFloat32Array()
			for j: int in 3:
				at.append(WindowCells.along_side(v[index[k + j]], side))
			at.sort()
			out.append(Vector3(side, at[0], at[2]))
	return out


func _cells(key: String) -> WindowCells:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var out := WindowCells.of(GlbFlattener.flatten(root, BuildingAssets.SKIP, true), key)
	root.free()
	return out


func test_no_window_of_a_home_is_split() -> void:
	var cells := _cells(HOME)
	assert_true(cells.alive, "three metres per storey")
	var picture := cells.picture()
	var panes := _panes(HOME)
	assert_true(panes.size() > 100)
	for p: Vector3 in panes:
		var from := floori(cells.room_at(int(p.x), p.y + 0.01))
		assert_eq(floori(cells.room_at(int(p.x), p.z - 0.01)), from, "pane %s" % p)
		var texel := floori((p.y + p.z) * 0.5 / WindowCells.TEXEL) + WindowCells.TEXELS / 2
		assert_eq(picture.get_pixel(texel, int(p.x)).r8, from, "far like near")


func test_borders() -> void:
	var two := WindowCells.borders(PackedVector2Array([Vector2(-3, -2), Vector2(1, 2)]))
	assert_eq(two.size(), 3, "two windows: %s" % two)
	assert_almost_eq(two[1], -0.5, 0.001, "in the middle of the wall")
	var pair := WindowCells.borders(PackedVector2Array([Vector2(0, 1), Vector2(1.25, 2.25)]))
	assert_eq(pair.size(), 2, "double window: one room")
	var band := WindowCells.borders(PackedVector2Array([Vector2(0, 9)]))
	assert_eq(band.size(), 4, "band of glass: three rooms")
	assert_eq(WindowCells.borders(PackedVector2Array()).size(), 0)


func test_televisions_in_flats_only() -> void:
	assert_true(HouseKind.has_flats(HOME))
	assert_true(HouseKind.has_flats("wolkenkratzer/wk_glas"))
	assert_false(HouseKind.has_flats("hochhaeuser/mt_scheibe"), "offices")
	assert_false(HouseKind.has_flats("wachen/bld_polizei"), "public house")
	assert_eq(_cells("altstadt/haus_hoch").first, 1, "not in the shop below")
	assert_false(_cells("wachen/bld_polizei").alive, "storeys of another height stay still")


func test_the_finished_meshes_carry_the_rooms() -> void:
	var near := BuildingAssets.near_mesh(HOME) as ArrayMesh
	var uvs: PackedVector2Array = near.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var rooms := 0
	for uv: Vector2 in uvs:
		rooms += int(uv.x < -0.5)
	assert_true(rooms > 100, "panes with a room: %d" % rooms)
	var far := BuildingAssets.far_mesh(HOME)
	var mat := far.surface_get_material(0) as ShaderMaterial
	if mat != null and mat.shader.resource_path == FarMerger.SHADER_PATH:
		assert_true(mat.get_shader_parameter("rooms_tex") != null, "far too")
