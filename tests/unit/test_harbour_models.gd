extends "res://tests/test_case.gd"
## Harbour buildings and quays ([HarbourModels]): what blocks, where one walks, and the stairs
## of the lighthouse ([LighthouseShaft]).

const QUAY := "hafen/harbor_mod_kai_12m"


func after_each() -> void:
	WalkDecks.clear()


func _placed(key: String, x := 0.0, z := 0.0, rot := 0.0) -> GlbPlacement:
	var rect := BuildingAssets.rect(key)
	return BuildingOverrides.to_placement({"key": key, "x": x, "z": z, "rot": rot}, rect)


func test_quays_are_no_walls() -> void:
	assert_true(YardModels.has(QUAY), "not solid as a whole")
	assert_true(SolidShapes.wanted(QUAY) and not SolidShapes.of(QUAY).is_empty(), "its bollards")
	assert_eq(YardModels.lift(QUAY), 0.0)
	assert_true(is_nan(YardModels.height_at(0.0, 4.0)), "the land itself is its floor")


func test_only_the_walls_are_the_footprint() -> void:
	for key: String in HarbourModels.WALLS:
		var box := BuildingAssets.aabb(key)
		var plot := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		assert_true(plot.grow(0.01).encloses(BuildingAssets.rect(key)), key)
	var lots := HarbourModels.lots([_placed(HarbourModels.CRUISE), _placed(QUAY)])
	assert_eq(lots.size(), 1, "one platform without grass")


func test_way_up_to_the_lighthouse() -> void:
	WalkDecks.clear()
	var house := _placed(HarbourModels.LIGHTHOUSE)
	HarbourModels.raise(null, [house])
	assert_almost_eq(house.transform.origin.y, -1.2, 0.001)
	assert_almost_eq(WalkDecks.height_at(-14.0, -6.6, 0.0), 0.05, 0.01, "jetty level with the land")
	var last := 0.05
	for i: int in 30:
		var y := WalkDecks.height_at(-10.1 + i * 0.1, -6.6, last)
		assert_true(y - last < WalkDecks.STEP_UP, "step at %d" % i)
		last = y
	assert_almost_eq(last, 1.55, 0.01, "in front of the door")


## The pontoons of the marina lie just above the water, a gangway leads up from the quay.
func test_from_the_quay_onto_the_pontoons() -> void:
	WalkDecks.clear()
	HarbourModels.raise(null, [_placed(HarbourModels.MARINA)])
	var way := PackedVector2Array(
		[Vector2(-12, 21.4), Vector2(-12, 14), Vector2(-9, 7), Vector2(-9, -1.5), Vector2(3, -1.5)]
	)
	way.append(Vector2(3, -14))
	var y := 0.0
	for i: int in way.size() - 1:
		for k: int in 41:
			var p := way[i].lerp(way[i + 1], k / 40.0)
			var next := WalkDecks.height_at(p.x, p.y, y)
			assert_false(is_nan(next), "deck at %s" % p)
			assert_true(absf(next - y) < WalkDecks.STEP_UP, "no jump at %s: %.2f" % [p, next - y])
			y = next
	assert_almost_eq(y, 0.1, 0.01, "above the water at %.1f" % WorldGround.Y_WATER)


## Beside the gangway nobody walks in under the raised platform.
func test_the_platform_edge_is_solid() -> void:
	var solids := SolidWorld.create()
	HarbourModels.raise(solids, [_placed(HarbourModels.MARINA)])
	for x: float in [-18.0, -13.5, -10.5, -4.0, 0.0, 12.0]:
		var z := 17.5 if x < -3.2 else 18.9
		assert_false(solids.is_open(Vector2(x, z), 0.0), "edge at %.1f" % x)
	assert_true(solids.is_open(Vector2(-12.0, 17.5), 0.0), "the gangway")


## The footbridge over the canal: one walks across on it, its parapets keep one from the water.
func test_across_the_canal() -> void:
	WalkDecks.clear()
	var key := HarbourModels.CANAL_BRIDGE
	assert_true(YardModels.has(key), "not solid as a whole")
	var y := 0.0
	for i: int in 57:
		var next := WalkDecks.height_at(0.5, -7.0 + i * 0.25, y)
		assert_true(is_nan(next), "nothing before it is placed")
	HarbourModels.raise(null, [_placed(key)])
	for i: int in 55:
		var next := WalkDecks.height_at(0.5, -6.75 + i * 0.25, y)
		assert_false(is_nan(next), "deck at %d" % i)
		assert_true(absf(next - y) < 0.07, "no step at %d" % i)
		y = next
	assert_almost_eq(y, 0.03, 0.02, "down to the path")
	assert_true(is_nan(WalkDecks.height_at(3.0, 0.0, 0.0)), "water beside it")
	var edges := SolidShapes.of(key)
	assert_true(edges.size() >= 10, "both parapets are solid")
	for i: int in range(0, edges.size(), 5):
		assert_true(absf(edges[i + 1]) - edges[i + 3] > 2.2, "the path stays free")


func test_ships_lie_in_the_water() -> void:
	assert_eq(YardModels.lift("fahrzeuge/ship_container"), WorldGround.Y_WATER)
	assert_false(HarbourModels.is_afloat("fahrzeuge/car_city_taxi"))


func test_furniture_and_seats_move_together() -> void:
	var stool := Vector3(2.3, 4.763, 16.35)
	assert_almost_eq(HarbourModels.moved(HarbourModels.CRUISE, stool).x, 2.0, 0.001)
	assert_eq(HarbourModels.moved(HarbourModels.FERRY, stool), stool)
	var outside := Vector3(-10.0, 4.763, 16.35)
	assert_eq(HarbourModels.moved(HarbourModels.CRUISE, outside), outside)


func test_lighthouse_stairs_are_open() -> void:
	var scene := load(BuildingAssets.path(LighthouseShaft.KEY)) as PackedScene
	var root := scene.instantiate() as Node3D
	var shell := InteriorMesh.surfaces(InteriorMesh.part(root, InteriorMesh.AUSSEN))
	root.free()
	var opened := LighthouseShaft.open(LighthouseShaft.KEY, shell.duplicate(true))
	for spot: Vector2 in [Vector2(3.5, 0.6), Vector2(4.6, -0.5), Vector2(2.4, -0.5)]:
		assert_true(_plates(shell, spot) >= 4, "closed before")
		assert_eq(_plates(opened, spot), 0, "open at %s" % spot)
	assert_true(_plates(opened, Vector2(3.5, 2.4)) >= 2, "the gallery stays")
	for surf: Array in opened:
		var arrays: Array = surf[0]
		var n := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		assert_eq((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), n)


## Level faces between the ground floor and the watch room over [param spot] (xz).
func _plates(shell: Array, spot: Vector2) -> int:
	var out := 0
	for surf: Array in shell:
		var verts: PackedVector3Array = surf[0][Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = surf[0][Mesh.ARRAY_INDEX]
		for t: int in range(0, idx.size(), 3):
			var tri := PackedVector3Array([verts[idx[t]], verts[idx[t + 1]], verts[idx[t + 2]]])
			var y := tri[0].y
			if y < 6.0 or y > 18.4 or absf(tri[1].y - y) > 0.01 or absf(tri[2].y - y) > 0.01:
				continue
			var flat := PackedVector2Array()
			for p: Vector3 in tri:
				flat.append(Vector2(p.x, p.z))
			out += int(Geometry2D.is_point_in_polygon(spot, flat))
	return out
