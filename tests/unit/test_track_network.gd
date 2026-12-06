extends "res://tests/test_case.gd"
## Track network: no open ends. Every end lies on another
## track, at the buffer stop in the main station, at the quay or at the edge of the map (ends
## of the lines are there, no longer at 2 km and beyond).

## From here a track runs into the fog (the West Valley line ends on the world map at 2.2 km).
const FAR_END := 2000.0
## Track ends closer than this to the map boundary count as "at the edge".
const EDGE_MARGIN := 80.0
const HBF_Z := 352.0
const QUAY_X: Array = [-940.0, -980.0]


func _plan() -> StreetPlanData:
	return StreetPlanData.load_file("res://resources/city/street_plan.json", GroundHeight.new())


func _on_other(p: Vector2, own: int, tracks: Array[StreetPlanData.Poly]) -> bool:
	for j: int in tracks.size():
		if j == own:
			continue
		var pts := tracks[j].points
		for i: int in pts.size() - 1:
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 1.0:
				return true
	return false


func _allowed(p: Vector2) -> bool:
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	var edge := map != null and not map.bounds.grow(-EDGE_MARGIN).has_point(p)
	return edge or p.length() > FAR_END or absf(p.y - HBF_Z) < 0.5 or QUAY_X.has(snappedf(p.x, 1.0))


func test_no_open_track_ends() -> void:
	var tracks := _plan().tracks
	for k: int in tracks.size():
		var pts := tracks[k].points
		for v: Vector3 in [pts[0], pts[pts.size() - 1]]:
			var p := Vector2(v.x, v.z)
			assert_true(_allowed(p) or _on_other(p, k, tracks), "offenes Gleisende bei %s" % p)


func test_buildings_keep_off_tracks() -> void:
	var corridors := CityBuildings.track_corridors(_plan())
	assert_true(corridors.size() > 100, "Streifen je Abschnitt")
	for p: GlbPlacement in TestRealCity.placements():
		assert_false(
			GlbPlacement.overlaps(p.footprint, corridors), "Gebäude %s auf Gleis" % p.model
		)
