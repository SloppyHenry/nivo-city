extends "res://tests/test_case.gd"
## The Rust version of the crossing search in JunctionGate must return exactly the same
## conflicts as the GDScript version (whole Altstadt map).


func test_rust_matches_gdscript() -> void:
	if not JunctionGateRust.active():
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(MapSource.LEGACY_PLAN, ground)
	var net := LaneNet.build(StreetGraph.build(plan), plan, null)
	JunctionGateRust.enabled = false
	var gd := JunctionGate.build(net).conflicts
	JunctionGateRust.enabled = true
	var rs := JunctionGate.build(net).conflicts
	assert_true(gd.size() > 100, "Karte hat ungeregelte Abbiegewege")
	assert_eq(rs.size(), gd.size(), "gleiche Zahl Abbiegewege")
	var differ := 0
	for link: int in gd:
		if not rs.has(link) or rs[link] != gd[link]:
			differ += 1
	assert_eq(differ, 0, "Konflikte je Abbiegeweg identisch (auch Reihenfolge)")
