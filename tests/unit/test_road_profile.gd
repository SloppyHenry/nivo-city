extends "res://tests/test_case.gd"
## Tests für RoadProfile: Glättung und Steigungslimit je Art, Brücken an
## Velabrücke und Nordbrücke mit Deck 4 m über Wasser, Kronserpentine steigt,
## water_level_at an Vela und Spiegelsee.

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.001

var _data: WorldMapData = null
var _field: HeightField = null
var _uses: LandUseMap = null


## Karte, Höhenfeld und Landnutzung laden (einmalig, nur gelesen).
func before_each() -> void:
	if _data == null:
		_data = WorldMapData.load_file(MAP_PATH)
		_field = HeightField.load_file()
		_uses = LandUseMap.from_map(_data)
	assert_true(_data != null and _field != null, "Kartendaten fehlen.")


## Alle Pfade mit Profil bauen; je Pfad gilt die Steigung außer an Brücken.
func _profiles() -> Array[RoadProfile]:
	var profiles: Array[RoadProfile] = []
	for path: RoadPath in RoadLoader.from_map(_data):
		profiles.append(RoadProfile.build(path, _field, _uses, _data))
	return profiles


## Keine Steigung über dem Limit, außer an Brücken; Proben liegen alle 5 m.
func test_no_grade_above_limit() -> void:
	for profile: RoadProfile in _profiles():
		var limit := RoadProfile.grade_limit(profile.path.kind)
		var worst := RoadProfile.max_grade(profile)
		assert_true(
			worst <= limit + EPS,
			"%s: Steigung %.3f über Limit %.3f." % [profile.path.name, worst, limit]
		)
		assert_true(profile.sample_count() >= 2, "zu wenig Proben.")


## Velabrücke (-1080, 1520) und Nordbrücke (150, -520): Brücke in der Nähe,
## Deck mindestens 4 m über dem Wasserpegel.
func test_bridges_at_vela_and_nordbruecke() -> void:
	var pois := [Vector2(-1080.0, 1520.0), Vector2(150.0, -520.0)]
	for poi: Vector2 in pois:
		var found_water_bridge := false
		for profile: RoadProfile in _profiles():
			for i: int in range(profile.sample_count()):
				if profile.flags[i] != RoadProfile.Flag.BRIDGE:
					continue
				var p := profile.path.point_at(float(i) * RoadProfile.SAMPLE_STEP)
				if Vector2(p.x, p.z).distance_to(poi) > 60.0:
					continue
				var level := WorldMapData.water_level_at(_data, p.x, p.z)
				if level <= -1e8:
					continue
				found_water_bridge = true
				assert_true(
					profile.heights[i] >= level + RoadProfile.DECK_ABOVE_WATER - EPS,
					"Deck nicht 4 m über Wasser bei (%.0f, %.0f)." % [p.x, p.z]
				)
		assert_true(found_water_bridge, "keine Wasser-Brücke bei (%.0f, %.0f)." % [poi.x, poi.y])


## Die Kronserpentine steigt von Kronau (Tal) hinauf Richtung Plateau.
func test_kronserpentine_climbs() -> void:
	var serpentine: RoadPath = null
	for path: RoadPath in RoadLoader.from_map(_data):
		if path.name == &"Kronserpentine":
			serpentine = path
	assert_true(serpentine != null, "Kronserpentine fehlt.")
	var profile := RoadProfile.build(serpentine, _field, _uses, _data)
	var climb := profile.height_at(serpentine.length()) - profile.height_at(0.0)
	assert_true(climb >= 150.0, "Serpentine steigt nur %.0f m." % climb)
	var end_terrain := _field.height_at(
		serpentine.point_at(serpentine.length()).x, serpentine.point_at(serpentine.length()).z
	)
	assert_true(end_terrain > 600.0, "Serpentine endet nicht am Plateau (%.0f m)." % end_terrain)


## height_at/world_y_at klemmen und rechnen das Datum ab.
func test_height_at_clamps_and_world_y() -> void:
	var path := RoadPath.new()
	path.kind = RoadPath.Kind.COUNTRY
	path.points = PackedVector3Array([Vector3(0.0, 212.0, 0.0), Vector3(50.0, 222.0, 0.0)])
	var profile := RoadProfile.build(path, _field, _uses, _data)
	assert_almost_eq(profile.height_at(-5.0), profile.heights[0], EPS, "s negativ geklemmt.")
	assert_almost_eq(
		profile.height_at(1000.0), profile.heights[profile.heights.size() - 1], EPS, "s zu groß."
	)
	assert_almost_eq(
		profile.world_y_at(0.0),
		profile.height_at(0.0) - HeightField.DATUM,
		EPS,
		"Datum nicht abgezogen."
	)


## water_level_at: Vela bei (0, -517) um 211,9 m, Spiegelsee-Mitte 228 m, Mitte ohne Wasser.
func test_water_level_at() -> void:
	var vela := WorldMapData.water_level_at(_data, 0.0, -517.0)
	assert_true(vela > 210.0 and vela < 214.0, "Vela-Pegel falsch: %.1f." % vela)
	var see := WorldMapData.water_level_at(_data, 2633.0, -909.0)
	assert_almost_eq(see, 228.0, 0.5, "Spiegelsee-Pegel.")
	var land := WorldMapData.water_level_at(_data, 0.0, 0.0)
	assert_true(land < -1e8, "Mitte ist Wasser? %.1f." % land)
