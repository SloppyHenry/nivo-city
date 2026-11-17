extends "res://tests/test_case.gd"
## Tests für RoadCorridor und die TerrainMesher-Integration (W2.3): Gelände unter
## jedem Straßenpunkt = Profil (±0,3 m), außer unter Brücken; Blend-Gewicht
## fällt über 12 m von 1 auf 0; Einschnitte senken das Gelände.

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.3

var _data: WorldMapData = null
var _field: HeightField = null
var _uses: LandUseMap = null
var _roads: RegionRoads = null


## Karte und Regionsstraßen einmal bauen (nur gelesen).
func before_each() -> void:
	if _roads == null:
		_data = WorldMapData.load_file(MAP_PATH)
		_field = HeightField.load_file()
		_uses = LandUseMap.from_map(_data)
		_roads = RegionRoads.build(_data, _field, _uses)
	assert_true(_roads != null and _roads.corridor != null, "Korridor fehlt.")


## Unter jedem Straßenpunkt (außer Brücken) ist die Korridor-Höhe das Profil ±0,3 m.
func test_terrain_follows_road_profile() -> void:
	var checked := 0
	var bridges := 0
	for profile: RoadProfile in _roads.profiles:
		var path := profile.path
		var s := 0.0
		while s <= path.length():
			var p := path.point_at(s)
			var q: Dictionary = _roads.corridor.query(p.x, p.z)
			if q.bridge:
				bridges += 1
			else:
				assert_almost_eq(
					float(q.y), profile.world_y_at(s), EPS, "Korridorhöhe bei s=%.0f." % s
				)
				assert_almost_eq(float(q.weight), 1.0, 0.001, "Gewicht innen ist nicht 1.")
				checked += 1
			s += 10.0
	assert_true(checked > 1000, "zu wenig Straßenpunkte geprüft: %d." % checked)
	assert_true(bridges > 0, "keine Brücken im Korridor.")


## Blend-Gewicht an einem synthetischen geraden Korridor: innen 1, bei halber
## Breite + 6 m etwa 0,5, über halber Breite + 12 m außen 0.
func test_blend_weight_falls_off_over_12m() -> void:
	var path := RoadPath.new()
	path.kind = RoadPath.Kind.COUNTRY
	path.points = PackedVector3Array(
		[Vector3(1000.0, 300.0, 1000.0), Vector3(2000.0, 300.0, 1000.0)]
	)
	var profile := RoadProfile.build(path, _field, _uses, _data)
	var corridor := RoadCorridor.build([profile])
	var half := RoadPath.half_width(path.kind) + RoadCorridor.SHOULDER
	# Ost-West-Weg bei z = 1000: rechts (Süden) ist +z
	assert_almost_eq(corridor.weight_at(1500.0, 1000.0), 1.0, 0.001, "innen.")
	assert_almost_eq(
		corridor.weight_at(1500.0, 1000.0 + half + 6.0), 0.5, 0.001, "halbes Gewicht bei +6 m."
	)
	assert_almost_eq(
		corridor.weight_at(1500.0, 1000.0 + half + RoadCorridor.BLEND + 1.0),
		0.0,
		0.001,
		"außerhalb von 12 m ist das Gewicht nicht 0."
	)


## Der TerrainMesher mischt im Korridor auf die Straßenhöhe (Kachel um einen Punkt).
func test_mesher_blends_corner_to_road() -> void:
	# Punkt auf der Oststraße, weit außerhalb des Rasters und ohne Brücke
	var profile: RoadProfile = null
	for cand: RoadProfile in _roads.profiles:
		if cand.path.name == &"Oststraße":
			profile = cand
	assert_true(profile != null, "Oststraße fehlt.")
	var s := profile.path.length() * 0.5
	var p := profile.path.point_at(s)
	assert_true(not profile.is_bridge_at(s), "Testpunkt liegt auf einer Brücke.")
	var origin := Vector2(floor(p.x / 256.0) * 256.0, floor(p.z / 256.0) * 256.0)
	var tile := TerrainMesher.build_tile(_field, _uses, origin, 8, _roads.corridor)
	var found := false
	for vert: Vector3 in tile.verts:
		if Vector2(vert.x, vert.z).distance_to(Vector2(p.x, p.z)) < 9.0:
			found = true
			var want := _profile_y_near(profile, s, vert)
			assert_almost_eq(vert.y, want, EPS, "Kachel-Ecke an der Straße ist nicht Profilhöhe.")
	assert_true(found, "kein Eckpunkt nahe dem Straßenpunkt.")


## Ohne Korridor bleibt die Kachel-Höhe das reine Gelände.
func test_mesher_without_corridor_keeps_terrain() -> void:
	var profile := _roads.profiles[0]
	var p := profile.path.point_at(profile.path.length() * 0.5)
	var origin := Vector2(floor(p.x / 256.0) * 256.0, floor(p.z / 256.0) * 256.0)
	var tile := TerrainMesher.build_tile(_field, _uses, origin, 32)
	var ground: float = _field.world_y(p.x, p.z)
	for vert: Vector3 in tile.verts:
		if Vector2(vert.x, vert.z).distance_to(Vector2(p.x, p.z)) < 33.0:
			assert_almost_eq(vert.y, ground, 0.6, "ohne Korridor wurde die Höhe verändert.")
			return
	assert_true(false, "kein Eckpunkt nahe dem Punkt.")


## Profilhöhe an der Wegstelle nahe [s], die dem Eckpunkt [vert] am nächsten liegt.
func _profile_y_near(profile: RoadProfile, s: float, vert: Vector3) -> float:
	var best_s := s
	var best_dist := 1e9
	for step: int in range(-48, 49):
		var cand := s + float(step) * 0.5
		var q := profile.path.point_at(cand)
		var dist := Vector2(q.x, q.z).distance_to(Vector2(vert.x, vert.z))
		if dist < best_dist:
			best_dist = dist
			best_s = cand
	return profile.world_y_at(best_s)
