extends "res://tests/test_case.gd"
## Alignment of the vehicle signals over all signal nodes of Neontal: pole at the
## sidewalk edge to the right of the incoming lane, arm across the incoming
## roadway, lights facing the traffic (measured on the real mesh, [AmpelCheck]).

const Check := preload("res://tests/helpers/ampel_check.gd")


## All signals that have [fault].
func _with_fault(fault: String) -> Array[int]:
	var graph := TestRealCity.graph()
	var layout := TestRealCity.layout()
	var out: Array[int] = []
	for k: int in layout.vehicle_count():
		if Check.faults(graph, layout, k).has(fault):
			out.append(k)
	return out


func test_every_signal_node_has_lights() -> void:
	var layout := TestRealCity.layout()
	assert_true(layout.vehicle_count() > 300, "Ampeln der Karte gefunden")


func test_arm_is_square_to_the_road() -> void:
	assert_eq(_with_fault("winkel"), [] as Array[int], "Ausleger 90° ± 5° zur Fahrbahn")


func test_lights_hang_over_incoming_lanes() -> void:
	assert_eq(_with_fault("licht_nicht_ueber_spur"), [] as Array[int], "Licht über Zufahrt")


func test_masts_stand_beside_the_road() -> void:
	assert_eq(_with_fault("mast_auf_fahrbahn"), [] as Array[int], "Mast neben der Fahrbahn")
	var graph := TestRealCity.graph()
	var on_road := Check.masts_on_any_road(graph, TestRealCity.layout())
	assert_eq(on_road.size(), 0, "kein Mast auf einer anderen Fahrbahn: %s" % on_road)


func test_lights_face_oncoming_traffic() -> void:
	assert_eq(_with_fault("blickrichtung"), [] as Array[int], "Schauseite zum Verkehr")


## Slanted junctions and junctions with more than four arms are included.
func test_map_covers_skewed_and_large_junctions() -> void:
	var layout := TestRealCity.layout()
	var arms := {}
	var skewed := 0
	for k: int in layout.vehicle_count():
		var n := layout.vehicle_intersections[k]
		arms[n] = int(arms.get(n, 0)) + 1
		var d := layout.vehicle_dirs[k]
		if absf(d.x) > 0.3 and absf(d.z) > 0.3:
			skewed += 1
	assert_true(skewed > 0, "schräge Arme geprüft")
	assert_true(arms.values().max() > 4, "Kreuzung mit mehr als vier Armen geprüft")


## Pole foot at the origin, lights at the end of an arm along +X.
func test_model_follows_mounting_rule() -> void:
	var foot := Check.mast_foot(TrafficLightAssets.housing_mesh("vehicle"))
	assert_true(foot.length() < 0.1, "Ursprung am Mastfuß: %s" % foot)
	for lamp: Vector3 in TrafficLightAssets.lamp_offsets("vehicle"):
		assert_true(lamp.x > 2.0 and absf(lamp.z) < 0.2, "Lampe entlang +X: %s" % lamp)
