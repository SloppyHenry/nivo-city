extends "res://tests/test_case.gd"
## Tests for TerrainHeight (Kronhöhe terrain): same values as
## `tools/dev/karten/kronhoehe_plan.py`, plan without terrain stays flat.

const KRON := "res://resources/karten/kronhoehe/street_plan.json"
const CITY1 := "res://resources/city/street_plan.json"


func test_kronhoehe_matches_generator() -> void:
	var g := TerrainHeight.for_plan(KRON)
	assert_true(g is TerrainHeight, "Kronhöhe-Plan hat Gelände")
	var cases := [
		[0.0, 0.0, 635.657],
		[800.0, 300.0, 491.686],
		[-900.0, -400.0, 541.146],
		[1500.0, 200.0, 230.026],
		[300.0, -1200.0, 537.202],
		[-1700.0, 1100.0, 392.431],
	]
	for c: Array in cases:
		var h := g.height_at(c[0], c[1])
		assert_true(absf(h - float(c[2])) < 0.01, "Höhe %s: %.3f" % [str(c), h])


func test_city1_stays_flat() -> void:
	var g := TerrainHeight.for_plan(CITY1)
	assert_true(not g is TerrainHeight, "Stadt 1 ohne meta.terrain")
	assert_eq(g.height_at(123.0, -45.0), 0.0, "flach")


## Plan points lie at the roadway height from the file, not below the terrain.
func test_kronhoehe_plan_loads_with_heights() -> void:
	var g := TerrainHeight.for_plan(KRON)
	var plan := StreetPlanData.load_file(KRON, g)
	assert_true(plan.roads.size() > 20, "Straßen geladen: %d" % plan.roads.size())
	var top := 0.0
	for r: StreetPlanData.Poly in plan.roads:
		for p: Vector3 in r.points:
			top = maxf(top, p.y)
	assert_true(top > 600.0, "Höhen aus [x, z, y] übernommen: %.1f" % top)


## Kronhöhe: all streets, paths and stairs within the plan's limits; with
## the default limits the grades would be too steep (a city on a hill needs its own limits).
func test_kronhoehe_grades_within_plan_limits() -> void:
	var plan := StreetPlanData.load_file(KRON, TerrainHeight.for_plan(KRON))
	var bad := StreetGrades.plan_violations(plan, plan.max_grade)
	assert_eq(bad.size(), 0, "Verstöße: %s" % str(bad))
	assert_true(plan.max_grade[StreetGraph.Class.MAIN] > 0.07, "MAIN 8 % aus dem Plan")
	var d9 := StreetGrades.plan_violations(plan, StreetGrades.MAX_GRADE)
	assert_true(d9.size() > 0, "mit D9 zu steil")


func test_city1_keeps_d9() -> void:
	var plan := StreetPlanData.load_file(CITY1, GroundHeight.new())
	assert_eq(plan.max_grade, StreetGrades.MAX_GRADE, "Stadt 1: D9")


## Normals: flat is exactly UP, a sloped surface tilts with the slope.
func test_normals_follow_slope() -> void:
	var flat := TerrainMesh.normals(
		PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]),
		PackedInt32Array([0, 1, 2])
	)
	assert_eq(flat[0], Vector3.UP, "eben")
	var ramp := TerrainMesh.normals(
		PackedVector3Array([Vector3(0, 0, 0), Vector3(10, 1, 0), Vector3(0, 0, 10)]),
		PackedInt32Array([0, 2, 1])
	)
	assert_true(ramp[0].y > 0.99 and ramp[0].x < -0.09, "geneigt: %s" % str(ramp[0]))


func test_terrain_mesh_follows_ground() -> void:
	var g := TerrainHeight.for_plan(KRON)
	var surf := TerrainMesh.build(g, 60.0)
	assert_true(surf.tris > 5000, "Gitter: %d Dreiecke" % surf.tris)
	var top := -INF
	var low := INF
	for v: Vector3 in surf.verts:
		top = maxf(top, v.y)
		low = minf(low, v.y)
	assert_true(top > 630.0 and top < 650.0, "Kuppe: %.2f" % top)
	assert_true(absf(low - (210.0 - TerrainMesh.SINK)) < 0.01, "Tal: %.2f" % low)


## Adjusted terrain: on the roadway street height, far away the natural
## slope, in between an embankment without a jump.
func test_conformed_ground_cut_and_fill() -> void:
	var nat := TerrainHeight.for_plan(KRON)
	var plan := StreetPlanData.new()
	var road := StreetPlanData.Poly.new()
	road.cls = StreetGraph.Class.MAIN
	var y := nat.height_at(800.0, 100.0) + 8.0
	road.points = [Vector3(800, y, 0), Vector3(800, y, 200)]
	plan.roads.append(road)
	var c := ConformedHeight.create(plan, nat)
	assert_true(absf(c.height_at(800.0, 100.0) - y) < 0.01, "auf der Fahrbahn (8 m Damm)")
	assert_true(absf(c.height_at(860.0, 100.0) - nat.height_at(860.0, 100.0)) < 0.01, "weit weg")
	var prev := c.height_at(800.0, 100.0)
	for k: int in range(1, 60):
		var h := c.height_at(800.0 + k, 100.0)
		assert_true(
			absf(h - prev) < 1.2, "kein Sprung (1:1 + Rundung) bei %d m: %.2f" % [k, h - prev]
		)
		prev = h
