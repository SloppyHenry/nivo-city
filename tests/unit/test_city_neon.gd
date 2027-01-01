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
		FileAccess.get_file_as_string(NeonMotifs.FILE),
		FileAccess.get_file_as_string(ShopSigns.LETTERS),
		false,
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
	var size := (load(NeonMotifs.ATLAS) as Texture2D).get_size()
	for m: Dictionary in _json(NeonMotifs.FILE):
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


## The letter that dies lies inside its picture, and no more than the shader knows ways.
func test_dying_letters_lie_in_their_picture() -> void:
	var broken := 0
	for m: Dictionary in _json(NeonMotifs.FILE):
		if not m.has("dying"):
			continue
		broken += 1
		var d: Array = m["dying"]
		assert_true(d[0] in [1.0, 2.0, 3.0], "%s: way %s" % [m["name"], d[0]])
		var field := Rect2(d[1], d[2], d[3], d[4])
		var whole := Rect2(0, 0, m["rect"][2], m["rect"][3])
		assert_true(whole.encloses(field) and field.has_area(), "%s: %s" % [m["name"], field])
	assert_true(broken > 5, "only %d signs have one" % broken)
	assert_true((_json(NeonMotifs.FILE) as Array).size() <= 192, "the shader holds 192 pictures")


func test_every_station_of_the_line_has_its_plate() -> void:
	for station: Dictionary in MapStore.load_map(MapSource.NEONTAL_DIR).metro["bahnhoefe"]:
		var plate := MetroPlate.of_station(str(station["name"]), 2.6)
		assert_true(plate != null, str(station["name"]))
		if plate != null:
			plate.free()
	assert_true(MetroPlate.of_station("Nirgendwo", 2.6) == null, "other maps: no plate")


## Houses with their own name on the model get no second one from the list of signs.
func test_houses_with_a_name_of_their_own_get_no_other() -> void:
	var config: Dictionary = _json(CityNeon.CONFIG)
	var named := 0
	for key: String in config["houses"]:
		var level: String = config["houses"][key]
		assert_true(config["levels"].has(level), "%s: %s" % [key, level])
		if not key.contains("/"):
			continue
		named += 1
		assert_true(BuildingAssets.exists(key), "no model %s" % key)
		for kind: String in ["band", "board", "roof"]:
			assert_eq(config["levels"][level][kind], 0.0, "%s: %s" % [key, kind])
	assert_true(named >= 6)


## The power station has its own mint lines on the models; it gets no tubes and no advertising.
func test_the_power_station_gets_no_neon_of_the_city() -> void:
	var config: Dictionary = _json(CityNeon.CONFIG)
	var level: Dictionary = config["levels"][config["houses"].get("kraftwerk", "calm")]
	for kind: String in level:
		assert_almost_eq(float(level[kind]), 0.0, 0.0001, kind)


func test_a_smaller_pool_still_starts_at_the_wall() -> void:
	var turned := Basis(Vector3.UP, 0.7) * Basis.from_scale(Vector3(4, 1, 5))
	var pool := Transform3D(turned, Vector3(3, 0, 8))
	var small := CityNeon._smaller(pool, 0.5)
	assert_true((small * Vector3(0, 0, -0.5)).is_equal_approx(pool * Vector3(0, 0, -0.5)))
	assert_almost_eq(small.basis.z.length(), 2.5, 0.001)
	var green := CityNeon._shine(NeonPalette.NEON_GREEN)
	assert_true(green.g < NeonPalette.NEON_GREEN.g * 0.6, "green shines weaker")


func _hilly_houses(heights: Array[float]) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for i: int in heights.size():
		var p := GlbPlacement.new()
		p.group = "altstadt"
		p.model = "haus_bar"
		p.area_name = "BAHNHOFSVIERTEL"
		var x := i * 20.0
		p.transform = Transform3D(Basis.IDENTITY, Vector3(x, heights[i], 0.0))
		p.footprint = PackedVector2Array(
			[Vector2(x - 5, -5), Vector2(x + 5, -5), Vector2(x + 5, 5), Vector2(x - 5, 5)]
		)
		out.append(p)
	return out


func _assert_neon_in_house_heights(
	buildings: CityBuildings, neon: CityNeon, house_h: float
) -> void:
	var n := buildings.placements.size()
	for pt: Vector3 in neon.lamps():
		var idx := clampi(roundi(pt.x / 20.0), 0, n - 1)
		var base_y := buildings.placements[idx].transform.origin.y
		assert_true(
			pt.y >= base_y - 1.0 and pt.y <= base_y + house_h + 1.0,
			"sign light at %s outside [%.1f..%.1f]" % [pt, base_y, base_y + house_h]
		)
	var plan := CityNeon._plan(buildings.placements, FileAccess.get_file_as_string(CityNeon.CONFIG))
	for t: Transform3D in plan["signs"]["transforms"]:
		var idx := clampi(roundi(t.origin.x / 20.0), 0, n - 1)
		var base_y := buildings.placements[idx].transform.origin.y
		assert_true(
			t.origin.y >= base_y and t.origin.y <= base_y + house_h + 4.0,
			"sign at %s outside [%.1f..%.1f]" % [t.origin, base_y, base_y + house_h]
		)
	for t: Transform3D in plan["pools"]["transforms"]:
		var idx := clampi(roundi(t.origin.x / 20.0), 0, n - 1)
		var base_y := buildings.placements[idx].transform.origin.y
		assert_almost_eq(t.origin.y, base_y, 0.05, "pool follows house base height")


func test_neon_follows_house_heights_on_hills_and_terrain_edits() -> void:
	var scene := Node3D.new()
	var buildings := CityBuildings.new()
	buildings.name = "Buildings"
	scene.add_child(buildings)
	buildings.placements = _hilly_houses([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var budget := LightBudget.new()
	budget.setup([Vector3(0, 0, 0)], [Color.WHITE])
	CityNeon.attach(scene, buildings.placements, budget)
	var first_count := (scene.get_node("CityNeon") as CityNeon).lamps().size()
	assert_true(first_count > 0, "houses should receive signs")
	var hill_y: Array[float] = [6.0, 12.0, 18.0, 4.0, 15.0, 9.0]
	var field := HeightField.create(Rect2(-40, -40, 220, 80))
	for z: int in field.rows:
		for x: int in field.cols:
			var wx := field.origin.x + x * field.cell
			field.heights[z * field.cols + x] = hill_y[clampi(roundi(wx / 20.0), 0, 5)]
	var cells := HouseCells.new()
	cells.setup(buildings)
	cells.ground = field
	assert_eq(cells.lift_area(Rect2(-40, -40, 220, 80)), hill_y.size())
	CityNeon.attach(scene, buildings.placements, budget)
	var neon := scene.get_node("CityNeon") as CityNeon
	assert_eq(neon.lamps().size(), first_count, "same sign count after lifting")
	assert_eq(budget._sources.size(), 1 + neon.lamps().size(), "old sign lights replaced")
	_assert_neon_in_house_heights(buildings, neon, BuildingAssets.aabb("altstadt/haus_bar").size.y)
	budget.free()
	scene.free()
