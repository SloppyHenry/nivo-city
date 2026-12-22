extends "res://tests/test_case.gd"
## Curbs run as smooth curves and the sidewalk keeps its width on the whole shipped map
## ([StreetSmoothCheck]). The remaining spots are known: turning circles that overlap a
## neighboring junction, and grid streets that open into the sidewalk of the main street.

const PLAN := "res://resources/city/street_plan.json"
const MAX_KINK := 15.0
const KNOWN_KINKS := 3
const KNOWN_CORNERS := 45
## Known width samples, of about 65000.
const KNOWN_NARROW := 80
const KNOWN_WIDE := 120


func test_curbs_and_sidewalks_of_the_shipped_map() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var res := StreetSmoothCheck.run(graph, StreetMesher.build(graph, plan))
	var text := StreetSmoothCheck.text(res)
	assert_true(int(res["knick"]["samples"]) > 10000, "Bordlinien gemessen: " + text)
	assert_true(int(res["schmal"]["samples"]) > 50000, "Gehwege gemessen: " + text)
	assert_true(float(res["knick"]["max"]) <= MAX_KINK, "größter Knick: " + text)
	assert_true(int(res["knick"]["count"]) <= KNOWN_KINKS, "Knicke: " + text)
	assert_true(int(res["ecke"]["count"]) <= KNOWN_CORNERS, "enge Ecken: " + text)
	assert_true(int(res["schmal"]["count"]) <= KNOWN_NARROW, "zu schmal: " + text)
	assert_true(int(res["breit"]["count"]) <= KNOWN_WIDE, "zu breit: " + text)


func test_flat_turns_get_a_larger_radius() -> void:
	var flat := StreetCurbCurve.radius(deg_to_rad(27.0), 10.0, true)
	var square := StreetCurbCurve.radius(deg_to_rad(90.0), 10.0, true)
	assert_true(flat > 40.0, "flacher Winkel: %.1f m" % flat)
	assert_almost_eq(square, 10.0, 0.01)


func test_curve_has_no_kink() -> void:
	var d1 := Vector2.RIGHT.rotated(deg_to_rad(27.0))
	var tip := Vector2(30.0, 0.0)
	var pts := PackedVector2Array([Vector2.ZERO])
	pts.append_array(
		StreetCurbCurve.between(Vector2.ZERO, Vector2.RIGHT, tip + d1 * 30.0, d1, 50.0)
	)
	pts.append(tip + d1 * 30.0)
	for k: int in range(1, pts.size() - 1):
		var turn := (pts[k] - pts[k - 1]).angle_to(pts[k + 1] - pts[k])
		assert_true(absf(turn) < deg_to_rad(StreetCurbCurve.STEP_DEG + 0.1), "Knick bei %d" % k)
