extends "res://tests/test_case.gd"
## The subway one can enter: openings in the ground, places in stations and trains for server
## and save game, the check of a passenger's way.

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")


func _layout() -> MetroLayout:
	return MetroLayout.of(Maps.make())


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()
	MetroLayout.forget()
	GroundOpenings.use(null)


func _area(arrays: Array) -> float:
	var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := 0.0
	for i: int in range(0, idx.size(), 3):
		out += (p[idx[i + 1]] - p[idx[i]]).cross(p[idx[i + 2]] - p[idx[i]]).length() * 0.5
	return out


func test_layout_of_the_map() -> void:
	var l := _layout()
	assert_true(l != null)
	assert_eq(l.halls.size(), 3)
	assert_eq(l.halls[0].name, "Westtor")
	assert_eq(l.shafts.size(), 12)
	assert_eq(l.shafts.filter(func(s: MetroLayout.Shaft) -> bool: return s.used).size(), 10)
	assert_true(l.lines[0].trains >= 2)
	for s: MetroLayout.Shaft in l.shafts:
		assert_almost_eq(s.xf.origin.y, 0.0, 0.001)
	var plain := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Leer")
	assert_true(MetroLayout.of(plain) == null)


func test_signs_tell_the_platform() -> void:
	var l := _layout()
	var ends: Array[String] = []
	for side: float in [-1.0, 1.0]:
		ends.append_array(l.signs(l.halls[0].id, side))
	ends.sort()
	assert_eq(ends, ["U1 → Parkallee", "Züge gegenüber"] as Array[String])
	var middle: Array[String] = []
	for side: float in [-1.0, 1.0]:
		middle.append_array(l.signs(l.halls[1].id, side))
	middle.sort()
	assert_eq(middle, ["U1 → Parkallee", "U1 → Westtor"] as Array[String])


func test_panes_stay_clear() -> void:
	var car := MetroKit.mesh("alt_mittelwagen")
	var clear := 0
	for i: int in car.get_surface_count():
		var mat := car.surface_get_material(i) as BaseMaterial3D
		if mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			clear += 1
	assert_eq(clear, 1)


func test_ground_opens_at_the_stairs() -> void:
	var m := Maps.make()
	GroundOpenings.use(m)
	assert_eq(GroundOpenings.count(), 10)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(
		[Vector3(-500, 0, -50), Vector3(500, 0, -50), Vector3(-500, 0, 150), Vector3(500, 0, 150)]
	)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	var before := _area(arrays)
	assert_almost_eq(before - _area(GroundOpenings.cut(arrays)), 10.0 * 2.5 * 7.5, 0.5)
	var doors := DoorClearance.new()
	GroundOpenings.add_to(doors)
	var s := MetroLayout.of(m).shafts[0]
	assert_true(doors.blocks(s.xf * Vector3(0, 0, -5)), "Weg zur Treppe bleibt frei")
	assert_true(doors.blocks(s.xf * Vector3(1, 0, 3)))
	assert_false(doors.blocks(s.xf * Vector3(6, 0, 0)))
	GroundOpenings.use(null)
	assert_eq(_area(GroundOpenings.cut(arrays)), before)


## Triangles of [param mesh] over the point [param at] (xz).
func _over(mesh: Mesh, at: Vector2) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := 0
	for i: int in range(0, idx.size(), 3):
		var c := [p[idx[i]], p[idx[i + 1]], p[idx[i + 2]]].map(
			func(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
		)
		out += int(Geometry2D.point_is_inside_triangle(at, c[0], c[1], c[2]))
	return out


func test_pavement_of_the_city_opens_at_the_stairs() -> void:
	assert_false(Maps.use().is_empty(), "; ".join(MapStore.last_errors))
	var streets := StreetBuilder.new()
	streets.build()
	var walk := (streets.get_node("Gehweg") as MeshInstance3D).mesh
	var covered := 0
	var beside := 0
	for s: MetroLayout.Shaft in MetroLayout.active().shafts:
		var at := Vector2(s.xf.origin.x, s.xf.origin.z)
		if s.used:
			covered += _over(walk, at)
		else:
			beside += _over(walk, at)
	streets.free()
	assert_eq(covered, 0, "Gehweg liegt über der Treppe")
	assert_true(beside > 0, "ohne Treppe bleibt der Gehweg ganz")


## The server's clock runs on while the game stands still for 0.6 s; the engine then counts only
## a part of it.
func test_shown_clock_makes_up_a_hitch_at_once() -> void:
	var clock := MetroClock.new()
	var server := 100.0
	for i: int in 60:
		server += 1.0 / 60.0
		clock.step(1.0 / 60.0, server)
	assert_almost_eq(clock.now, server, 0.001)
	server += 0.6
	for i: int in 8:
		clock.step(1.0 / 60.0, server)
	assert_true(absf(clock.now - server) < 0.15, "%.2f s off" % (clock.now - server))
	var before := clock.now
	server += 0.1 + 1.0 / 60.0
	clock.step(1.0 / 60.0, server)
	assert_true(clock.now - before < 0.03, "a small correction stays smooth")


func test_places_are_checked() -> void:
	var train := MetroPlace.in_train(1, 0, 2, Vector3(0.5, 0.95, -5.0))
	assert_eq(ServerPlace.of(JSON.parse_string(JSON.stringify(train))), train)
	var hall := MetroPlace.in_station(Vector3(-300, -5.95, 0), Vector3(-280, -5, 5))
	assert_eq(ServerPlace.of(JSON.parse_string(JSON.stringify(hall))), hall)
	assert_true(ServerPlace.same(train, hall), "unten sieht man sich")
	assert_true(ServerPlace.same(train, {}), "auch von der Treppe aus")
	assert_false(ServerPlace.same(train, ServerPlace.home_of("a")))
	assert_eq(ServerPlace.of({"gebaeude": train["gebaeude"], "stock": 2}), {}, "ohne Lage")
	assert_eq(ServerPlace.of(train.merged({"lage": [90.0, 0.0, 0.0]}, true)), {}, "neben dem Wagen")
	assert_eq(ServerPlace.of(train.merged({"lage": [NAN, 0.0, 0.0]}, true)), {})


func test_server_follows_the_passenger() -> void:
	assert_false(Maps.use().is_empty(), "; ".join(MapStore.last_errors))
	var l := MetroLayout.active()
	var p := PlayerRecord.new()
	p.mode = PlayerModeSwitch.Mode.FUSS
	p.budget = 1.5
	var place := MetroPlace.in_train(1, 0, 1, Vector3(0.3, 0.95, 2.0))
	var running := 0.0
	var native := l.lines[0].native
	while (native.call(&"trains", running) as PackedFloat64Array)[2] < 13.0:
		running += 1.0
	for i: int in 30:
		var now := running + i * 0.1
		var at: Vector3 = MetroRules.train_spot(l, place, now)
		var pos := Vector2(at.x, at.z)
		var msg := {"ort": place}
		assert_eq(MetroRules.refusal(p, msg, pos, p.mode, now), "")
		if i > 0:
			assert_true(MovementCheck.allow(p, pos, p.mode, now, 0, place), "Schritt %d" % i)
		p.position = pos
		p.seen_at = now
		p.place = place
	var far := p.position + Vector2(0, 60)
	assert_false(MetroRules.refusal(p, {"ort": place}, far, p.mode, running).is_empty())
	assert_false(MovementCheck.allow(p, far, p.mode, running + 3.1, 0, {}), "Sprung aus dem Zug")
	MetroRules.land(p)
	assert_false(MetroPlace.is_train(p.place), "Wiederkommen am Bahnsteig")
	var hall := l.nearest(p.position)
	assert_almost_eq(MetroPlace.spot(p.place).y, hall.xf.origin.y + MetroLayout.PLATFORM, 0.02)


func test_station_walls_and_floors_keep_their_pictures() -> void:
	for wall: String in ["fliesen", "beton", "glas"]:
		for kind: String in ["kopf", "mittel"]:
			var mesh := MetroKit.module(kind, wall, Color.CYAN)
			var seen := {}
			for i: int in mesh.get_surface_count():
				var mat := mesh.surface_get_material(i)
				if not SurfaceRelief.is_tiled(mat):
					continue
				var key := mat.resource_name
				assert_false(seen.has(key), "%s ist im Modul geteilt" % key)
				seen[key] = true
				var arrays := mesh.surface_get_arrays(i)
				assert_true(arrays[Mesh.ARRAY_TANGENT] != null, key + " ohne Relief")
				assert_true(arrays[Mesh.ARRAY_TEX_UV] != null, key + " ohne Kachelmaß")
			assert_true(seen.has("vx_flaeche_ubahn_boden_bahnsteig"), "Bahnsteig ohne Bild")
			assert_true(seen.size() >= 4, "%s %s: %s" % [kind, wall, seen.keys()])


func test_the_light_of_a_station_fades_through_its_openings() -> void:
	assert_eq(MetroLight.share(-MetroLight.INWARDS), 1.0, "even inside")
	assert_eq(MetroLight.share(MetroLight.SPILL), 0.0, "gone in the tunnel")
	var last := 1.0
	for i: int in 81:
		var now := MetroLight.share(-MetroLight.INWARDS + i * 0.25)
		assert_true(now <= last and last - now < 0.03, "no jump at %d" % i)
		last = now


func test_a_station_has_the_track_bed_of_the_tunnels() -> void:
	var l := _layout()
	var bed: Array = l.native.call(&"bed", l.halls[0].id)
	var tiles: Array[int] = []
	for i: int in range(1, bed.size(), 2):
		tiles.append(bed[i])
	for name: String in ["schotter", "schwelle_beton", "schienenkopf", "pfeiler"]:
		assert_true(MetroTunnels.TILES.find(name) in tiles, "%s in the station" % name)
	var to_hall := l.halls[0].xf.affine_inverse()
	# Only the slanted curb stones reach into the tunnel (1.2 m).
	var far := 0.0
	for p: Vector3 in bed[0]:
		far = maxf(far, absf((to_hall * p).z) - l.halls[0].length * 0.5)
	assert_true(far > 1.1 and far < 1.21, "reaches %.2f m into the tunnel" % far)
	var open := Vector2.ZERO
	var t: PackedFloat64Array = l.native.call(&"tracks")
	for i: int in range(0, t.size(), 2):
		open += l.native.call(&"mouths", int(t[i])) as Vector2
	assert_eq(open, Vector2(2.0, 2.0), "both tunnels open into stations")
