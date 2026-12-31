extends "res://tests/test_case.gd"
## IndustryFence and IndustryBusinesses: one business per block, one gate
## per area at a free spot, fence open at the gate.

const GATE := Rect2(-10, -5, 20, 10)


func _lot() -> Array[PackedVector2Array]:
	return [PackedVector2Array([Vector2(0, 0), Vector2(80, 0), Vector2(80, 60), Vector2(0, 60)])]


func test_business_is_stable_and_typed() -> void:
	var a := IndustryBusinesses.business("INDUSTRIE", Vector2(300, -100))
	assert_eq(a, IndustryBusinesses.business("INDUSTRIE", Vector2(301, -101)), "fest je Block")
	assert_true(IndustryBusinesses.BUSINESSES.has(a), "bekannter Betrieb")
	assert_eq(IndustryBusinesses.business("ALTSTADT", Vector2.ZERO), "", "keine Industrie")


func test_gate_on_longest_free_edge() -> void:
	var none: Array[PackedVector2Array] = []
	var gates := IndustryFence.plan_gates(_lot(), none, GATE)
	assert_eq(gates.size(), 1, "ein Tor")
	var c := Vector2.ZERO
	for v: Vector2 in gates[0].footprint:
		c += v / gates[0].footprint.size()
	assert_almost_eq(c.x, 40.0, 0.5, "Mitte der langen Kante")


func test_gate_avoids_buildings() -> void:
	var hall := PackedVector2Array(
		[Vector2(20, -1), Vector2(60, -1), Vector2(60, 20), Vector2(20, 20)]
	)
	var gates := IndustryFence.plan_gates(_lot(), [hall] as Array[PackedVector2Array], GATE)
	assert_eq(gates.size(), 1, "Tor woanders")
	assert_false(
		GlbPlacement.overlaps(gates[0].footprint, [hall] as Array[PackedVector2Array]),
		"nicht in der Halle"
	)


func test_fence_open_at_gate() -> void:
	var none: Array[PackedVector2Array] = []
	var gates := IndustryFence.plan_gates(_lot(), none, GATE)
	var lines := IndustryFence.lines(_lot(), gates, GATE)
	assert_eq(lines.size(), 1, "ein Zaunzug mit Lücke")
	var line := lines[0]
	assert_true(line[0].distance_to(line[line.size() - 1]) > 18.0, "Lücke fürs Tor")
	var cells := IndustryFenceMesh.build(lines, GroundHeight.new())
	assert_true(cells.size() > 1, "ein Netz je Feld")
	var length := 0.0
	for i: int in line.size() - 1:
		length += line[i].distance_to(line[i + 1])
	var area := 0.0
	for mesh: ArrayMesh in cells.values():
		var faces := mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for k: int in range(0, faces.size(), 3):
			area += (faces[k + 1] - faces[k]).cross(faces[k + 2] - faces[k]).length() * 0.5
	assert_almost_eq(area, length * (IndustryFence.HEIGHT - 0.2), 0.5, "Gitter vollständig")


func test_fence_open_at_building_entrance() -> void:
	var none: Array[GlbPlacement] = []
	var doors := DoorClearance.new()
	# Entrance on the west edge (x = 0), facing out (-x); fence runs at x = -0.5.
	doors.add_zone(Vector2(0, 30), Vector2(-1, 0), 1.6)
	var lines := IndustryFence.lines(_lot(), none, GATE, doors)
	assert_eq(lines.size(), 1, "ein Zaunzug mit Lücke")
	for line: PackedVector2Array in lines:
		for v: Vector2 in line:
			assert_false(doors.blocks(Vector3(v.x, 0.0, v.y)), "kein Gitter im Eingang")


func test_fence_open_where_a_street_runs() -> void:
	var none: Array[GlbPlacement] = []
	var g := TestRealCity.graph()
	var roads := RoadCover.new(g)
	var on := g.edges[0].points[0].lerp(g.edges[0].points[1], 0.5)
	var lot: Array[PackedVector2Array] = [Transform2D(0.0, Vector2(on.x - 40.0, on.z)) * _lot()[0]]
	for line: PackedVector2Array in IndustryFence.lines(lot, none, GATE, null, roads):
		for v: Vector2 in line:
			assert_false(roads.on_road(v, 0.0), "kein Zaun auf der Fahrbahn")


## Both driveways of a gate stay free, out over the sidewalk and in through the gate.
func test_driveways_stay_free() -> void:
	var none: Array[PackedVector2Array] = []
	var gates := IndustryFence.plan_gates(_lot(), none, GATE)
	var doors := DoorClearance.build(gates)
	var xf := gates[0].transform
	for x: float in IndustryFence.LANES:
		for z: float in [-10.0, -7.0, -5.0, 0.0]:
			assert_true(doors.blocks(xf * Vector3(x, 0.0, z)), "Fahrspur %s/%s" % [x, z])
	assert_false(doors.blocks(xf * Vector3(0.0, 0.0, -7.0)), "vor dem Pförtnerhaus")
	assert_false(doors.blocks(xf * Vector3(11.0, 0.0, -7.0)), "neben dem Tor")


## Whoever paints another district over a factory block in the map editor gets rid of its fence.
func test_no_fence_after_painting_another_district() -> void:
	var c := BuildingOverrides.centroid_of(_lot()[0])
	var spot := {"name": "ALTSTADT", "x": c.x, "z": c.y}
	var town: Array[Dictionary] = [spot]
	assert_true(IndustryFence.still_industry(_lot(), town).is_empty(), "old town has none")
	var other: Array[Dictionary] = [{"name": "ALTSTADT", "x": c.x + 5000.0, "z": c.y}]
	assert_eq(IndustryFence.still_industry(_lot(), other), _lot(), "painted elsewhere")
	var same: Array[Dictionary] = [spot.merged({"name": "INDUSTRIE_OST"}, true)]
	assert_eq(IndustryFence.still_industry(_lot(), same), _lot(), "industry stays industry")
