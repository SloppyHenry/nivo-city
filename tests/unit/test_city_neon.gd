extends "res://tests/test_case.gd"
## Neon on houses: lists fit together, places on a simple house, same result every time.


## A plain block, 10 m wide, 12 m high, with its foot at the origin.
func _block() -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = Vector3(10.0, 12.0, 8.0)
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in verts.size():
		verts[i] += Vector3.UP * 6.0
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _plan(config: String, count: int) -> Dictionary:
	var of := PackedInt32Array()
	var places: Array[Transform3D] = []
	var areas := PackedStringArray()
	for i: int in count:
		of.append(0)
		places.append(Transform3D(Basis.IDENTITY, Vector3(i * 14.0, 3.0, 0.0)))
		areas.append("BAHNHOFSVIERTEL")
	var spots: Array[PackedFloat32Array] = [CityNeon.bake(_block())]
	var feet: Array[Rect2] = [Rect2(-5.0, -4.0, 10.0, 8.0)]
	return ClassDB.class_call_static(
		CityNeon.NATIVE,
		&"plan",
		config,
		FileAccess.get_file_as_string(CityNeon.SIGNS),
		PackedStringArray(["haeuser/block"]),
		spots,
		feet,
		of,
		places,
		areas
	)


func test_colors_stand_in_palette_order() -> void:
	var config: Dictionary = _json(CityNeon.CONFIG)
	assert_eq((config["colors"] as Array).size(), NeonPalette.NEON_COLORS.size())
	for area: String in config["quarters"]:
		for color: String in config["quarters"][area]["colors"]:
			assert_true(color in config["colors"], "%s: %s" % [area, color])


func test_motifs_lie_inside_the_atlas() -> void:
	var size := (load(CityNeon.ATLAS) as Texture2D).get_size()
	for m: Dictionary in _json(CityNeon.SIGNS):
		var r: Array = m["rect"]
		var inside := Rect2(Vector2.ZERO, size).encloses(Rect2(r[0], r[1], r[2], r[3]))
		assert_true(inside, "%s outside the atlas" % m)


func test_block_gets_places_and_neon_stays_near_it() -> void:
	var mesh := _block()
	assert_true(not CityNeon.bake(mesh).is_empty(), "no places on a plain block")
	var plan := _plan(FileAccess.get_file_as_string(CityNeon.CONFIG), 30)
	var row := AABB(Vector3(-5.0, 3.0, -4.0), Vector3(29 * 14.0 + 10.0, 12.0, 8.0)).grow(6.0)
	var total := 0
	for kind: String in ["tubes", "signs"]:
		for t: Transform3D in plan[kind]["transforms"]:
			total += 1
			assert_true(row.has_point(t.origin), "%s floats at %s" % [kind, t.origin])
	assert_true(total > 10, "only %d pieces on 30 houses" % total)


func test_same_houses_same_neon() -> void:
	var text := FileAccess.get_file_as_string(CityNeon.CONFIG)
	assert_eq(_plan(text, 12), _plan(text, 12))


## The option against flashing light stops the swelling, and only while it is on.
func test_option_stops_the_swelling() -> void:
	var none: Array[GlbPlacement] = []
	var neon := CityNeon.build(none)
	assert_true(neon != null, "native library missing")
	var before := Settings.data.display.reduce_flashing
	for on: bool in [true, false]:
		Settings.data.display.reduce_flashing = on
		neon._on_settings_changed(&"display")
		for mat: ShaderMaterial in neon._alive:
			assert_eq(mat.get_shader_parameter(&"swell"), 0.0 if on else 1.0)
	Settings.data.display.reduce_flashing = before
	neon.free()


func test_a_smaller_pool_still_starts_at_the_wall() -> void:
	var turned := Basis(Vector3.UP, 0.7) * Basis.from_scale(Vector3(4, 1, 5))
	var pool := Transform3D(turned, Vector3(3, 0, 8))
	var small := CityNeon._smaller(pool, 0.5)
	assert_true((small * Vector3(0, 0, -0.5)).is_equal_approx(pool * Vector3(0, 0, -0.5)))
	assert_almost_eq(small.basis.z.length(), 2.5, 0.001)
	var green := CityNeon._shine(NeonPalette.NEON_GREEN)
	assert_true(green.g < NeonPalette.NEON_GREEN.g * 0.6, "green shines weaker")
