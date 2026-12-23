extends "res://tests/test_case.gd"
## Snow: ruts of wheels, what stays of them, the lanes' own ruts, dry rooms and moving things.


func _piece(at: Vector2, press := 0.2) -> PackedFloat32Array:
	return SnowRut.make(
		at, at + Vector2(0.0, 1.0), Vector2.RIGHT, Vector2.RIGHT, SnowTrails.RUT_HALF_M, press
	)


func test_map_fills_the_nearest_squares_first_and_only_once() -> void:
	var map := SnowTrailMap.new()
	var all := SnowTrails.TILES * SnowTrails.TILES
	var here := SnowTrailMap.tile_of(Vector2(5.0, 5.0))
	var first := map.follow(Vector2(5.0, 5.0))
	assert_eq(first.size(), SnowTrailMap.FILLS)
	assert_eq(first[0], here)
	var filled := 0
	for round: int in all:
		var todo := map.follow(Vector2(5.0, 5.0))
		if todo.is_empty():
			break
		for tile: Vector2i in todo:
			map.fill(tile, PackedFloat32Array(), PackedFloat32Array())
			filled += 1
		map._used = 0
	assert_eq(filled, all)
	# 16 m on only one new row has to be filled; the repeated map holds no foreign ruts.
	var row := map.follow(Vector2(21.0, 5.0))
	assert_eq(row.size(), SnowTrailMap.FILLS)
	for tile: Vector2i in row:
		assert_eq(tile.x, here.x + SnowTrails.TILES / 2)
	map.free()


func test_shader_reach_stays_inside_the_filled_squares() -> void:
	var edge := SnowTrails.SIZE * SnowTrails.METERS_PER_PX
	assert_almost_eq(edge, SnowTrails.TILES * SnowTrails.TILE_M)
	var filled := edge * 0.5 - SnowTrails.TILE_M * 0.5
	assert_true(SnowTrails.REACH_M < filled)
	var code := FileAccess.get_file_as_string("res://assets/shaders/weather_snow.gdshaderinc")
	assert_true(code.contains("SNOW_RUT_FADE = vec2(75.0, 108.0)"))
	assert_true(108.0 < filled)


func test_log_keeps_ruts_and_lets_snow_fill_them() -> void:
	var log := SnowTrackLog.new()
	log.add(_piece(Vector2(8.0, 8.0)))
	log.age += 0.25
	log.add(_piece(Vector2(8.0, 8.0)))
	var kept := log.in_tile(Vector2i(0, 0))
	assert_eq(kept.size(), 2 * SnowRut.FLOATS)
	assert_almost_eq(kept[SnowRut.FLOATS - 1], 0.15, 0.001)
	assert_almost_eq(kept[2 * SnowRut.FLOATS - 1], 0.2, 0.001)
	assert_true(log.in_tile(Vector2i(3, 0)).is_empty())
	log.add(_piece(Vector2(15.95, 8.0)))
	assert_eq(log.in_tile(Vector2i(1, 0)).size(), SnowRut.FLOATS, "on the edge: in both squares")
	for i: int in SnowTrackLog.PIECES * 2:
		log.add(_piece(Vector2(8.0, 8.0)))
	assert_true(log.in_tile(Vector2i(0, 0)).size() <= SnowTrackLog.PIECES * SnowRut.FLOATS)


func test_lane_ruts_follow_the_lane_and_its_speed() -> void:
	var net := LaneNet.new()
	for speed: float in [8.3, 13.9]:
		var lane := LaneNet.Piece.new()
		lane.points = PackedVector3Array([Vector3(8, 0, 1), Vector3(8, 0, 5), Vector3(8, 0, 9)])
		lane.speed = speed
		net.pieces.append(lane)
	assert_true(
		SnowLaneRuts.strength(net.pieces[0]) < SnowLaneRuts.strength(net.pieces[1]), "main road"
	)
	var ruts := SnowLaneRuts.new()
	ruts.index(net)
	var out := ruts.in_tile(Vector2i(0, 0))
	assert_eq(out.size(), 2 * 2 * 2 * SnowRut.FLOATS)
	assert_almost_eq(absf(out[0] - 8.0), SnowLaneRuts.HALF_TRACK, 0.001)
	assert_true(ruts.in_tile(Vector2i(4, 0)).is_empty())


func _box(size: Vector3, at: Vector3) -> Array:
	var mesh := BoxMesh.new()
	mesh.size = size
	var arrays := mesh.get_mesh_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in v.size():
		v[i] += at
	arrays[Mesh.ARRAY_VERTEX] = v
	return arrays


## A hall with a desk under a roof, a sill at its wall and a slab in the open next to it.
func test_no_caps_under_the_own_roof() -> void:
	var surfaces := [
		_box(Vector3(12.0, 0.4, 12.0), Vector3(0.0, 8.0, 0.0)),
		_box(Vector3(2.0, 1.0, 1.0), Vector3(0.0, 0.5, 0.0)),
		_box(Vector3(2.0, 0.1, 0.8), Vector3(0.0, 3.0, 6.0)),
		_box(Vector3(2.0, 0.1, 0.2), Vector3(0.0, 5.0, 6.1)),
		_box(Vector3(4.0, 0.4, 4.0), Vector3(12.0, 0.2, 0.0)),
	]
	var tops := {}
	var arrays := SnowCaps.build_arrays(surfaces)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for v: Vector3 in verts:
		tops[roundi(v.y * 100.0)] = true
	assert_true(tops.has(820), "roof")
	assert_true(tops.has(305), "sill at the wall")
	assert_false(tops.has(505), "thin ledge on the facade")
	assert_true(tops.has(40), "slab in the open")
	assert_false(tops.has(100), "desk in the hall")


## The top of a crown box that stands askew carries a cushion, on a building it is a slope.
func test_askew_crowns_carry_snow() -> void:
	var arrays := _box(Vector3(1.5, 1.0, 1.5), Vector3.ZERO)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	arrays[Mesh.ARRAY_VERTEX] = Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3.ZERO) * v
	assert_false(SnowCaps.build_arrays([arrays], SnowCaps.PLANT).is_empty())
	assert_true(SnowCaps.build_arrays([arrays], SnowCaps.PROP).is_empty())


## A crown cut into tiny faces gets one closed cushion on top, none underneath; a petal none.
func test_plants_carry_one_closed_cushion() -> void:
	var crown := PlaneMesh.new()
	crown.size = Vector2(0.8, 0.8)
	crown.subdivide_width = 7
	crown.subdivide_depth = 7
	var petal := PlaneMesh.new()
	petal.size = Vector2(0.1, 0.1)
	var top := crown.get_mesh_arrays()
	var under := top.duplicate(true)
	under[Mesh.ARRAY_VERTEX] = (
		Transform3D(Basis(Vector3.RIGHT, PI), Vector3.DOWN)
		* (top[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	)
	var cap := SnowCaps.build_arrays([top], SnowCaps.PLANT)
	var normals: PackedVector3Array = cap[Mesh.ARRAY_NORMAL]
	assert_eq(normals.count(Vector3.UP), 8 * 8 * 6, "every small face")
	assert_eq(normals.size() - normals.count(Vector3.UP), 4 * 8 * 12, "walls only at the rim")
	assert_true(SnowCaps.build_arrays([under], SnowCaps.PLANT).is_empty(), "underneath")
	assert_true(SnowCaps.build_arrays([petal.get_mesh_arrays()], SnowCaps.PLANT).is_empty())


func test_moving_things_stay_out_of_the_roof_map() -> void:
	var bus := Node3D.new()
	var body := MeshInstance3D.new()
	bus.add_child(body)
	SnowShelter.skip(bus)
	var shelter := SnowShelter.new()
	assert_eq(body.layers, 1 << (SnowShelter.MOVING_LAYER - 1))
	assert_eq(body.layers & CityMirror.SEEN, 0, "the water's rarely renewed mirror leaves it out")
	shelter.free()
	bus.free()


func test_weather_is_silent_indoors() -> void:
	var sound := WeatherSound.new()
	sound.show_weather(1.0, 1.0)
	assert_almost_eq(sound._rain.volume_db, SoundPaths.RAIN_DB, 0.01)
	sound.indoors = true
	sound._process(WeatherSound.DOOR_FADE_S)
	sound.show_weather(1.0, 1.0)
	assert_eq(sound._rain.volume_db, WeatherSound.SILENT_DB)
	assert_eq(sound._wind.volume_db, WeatherSound.SILENT_DB)
	for n: Node in [sound._rain, sound._wind, sound._thunder]:
		n.free()
	sound.free()
