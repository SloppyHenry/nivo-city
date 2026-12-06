extends "res://tests/test_case.gd"
## The Rust versions in street building (StreetClip, composite heights) must be bit-identical
## to the GDScript version:
## build a dense window of the old-town map once with and once without Rust.


func _build(rect: Rect2, native: bool) -> StreetMesher.MeshSet:
	StreetClipRust.enabled = native
	StreetHeightRust.enabled = native
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(MapSource.LEGACY_PLAN, ground)
	var sub := RoadSubPlan.make(plan, rect, RoadRebuild.RIM)
	var meshes := StreetMesher.build(StreetGraph.build(sub), sub)
	StreetClipRust.enabled = true
	StreetHeightRust.enabled = true
	return meshes


func _same(a: StreetMesher.Surface, b: StreetMesher.Surface, what: String) -> void:
	assert_eq(a.tris, b.tris, what + ": Dreieckzahl")
	assert_true(a.verts == b.verts, what + ": Ecken bitgleich")
	assert_true(a.uvs == b.uvs, what + ": UVs bitgleich")
	assert_true(a.indices == b.indices, what + ": Indizes bitgleich")


func test_rust_matches_gdscript() -> void:
	if not (StreetClipRust.active() and StreetHeightRust.active()):
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	for rect: Rect2 in [Rect2(-256, -256, 64, 64), Rect2(-64, -64, 128, 128)]:
		var gd := _build(rect, false)
		var rs := _build(rect, true)
		assert_true(gd.asphalt.tris > 0, "Fenster enthält Straßen")
		_same(gd.asphalt, rs.asphalt, "Asphalt")
		_same(gd.sidewalk, rs.sidewalk, "Gehweg")
		_same(gd.curb, rs.curb, "Bordstein")
