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
	var mesh := IndustryFenceMesh.build(lines, GroundHeight.new())
	assert_eq(mesh.get_surface_count(), 3, "Gitter, Pfosten, Handlauf")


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
