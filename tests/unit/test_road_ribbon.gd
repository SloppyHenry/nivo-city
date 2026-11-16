extends "res://tests/test_case.gd"
## Tests für RoadRibbon: Asphaltband (Quads, UV, Farbe, Breite, Profilhöhe),
## Markierungen strichig/durchgezogen, Brücken-Geländer und Pfeiler bis zum Boden.

const MAP_PATH := "res://resources/world/world_map.json"
const EPS := 0.001

var _data: WorldMapData = null
var _field: HeightField = null
var _uses: LandUseMap = null


## Karte laden (einmalig).
func before_each() -> void:
	if _data == null:
		_data = WorldMapData.load_file(MAP_PATH)
		_field = HeightField.load_file()
		_uses = LandUseMap.from_map(_data)
	assert_true(_data != null and _field != null, "Kartendaten fehlen.")


## Ein gerader Weg mit Profil als Test-Fixture (100 m, Gelände aus der Karte).
func _straight_profile(kind: RoadPath.Kind = RoadPath.Kind.COUNTRY) -> RoadProfile:
	var path := RoadPath.new()
	path.kind = kind
	path.points = PackedVector3Array(
		[Vector3(1000.0, 300.0, 1000.0), Vector3(1100.0, 300.0, 1000.0)]
	)
	return RoadProfile.build(path, _field, _uses, _data)


## Asphaltband: 10 Quads bei 100 m, je 4 Ecken/6 Indizes, UV = Welt-xz, Höhe = Profil.
func test_asphalt_band_geometry() -> void:
	var profile := _straight_profile()
	var surf := RoadRibbon.asphalt(profile.path, profile, NeonPalette.ASPHALT)
	assert_eq(surf.verts.size(), 40, "4 Ecken je Quad.")
	assert_eq(surf.indices.size(), 60, "6 Indizes je Quad.")
	for i: int in range(surf.verts.size()):
		assert_eq(surf.uvs[i], Vector2(surf.verts[i].x, surf.verts[i].z), "UV ist nicht Welt-xz.")
		assert_eq(surf.colors[i], NeonPalette.ASPHALT, "Farbe falsch.")
	var half := RoadPath.half_width(RoadPath.Kind.COUNTRY)
	# Ecken 0 und 1 liegen bei lat -half/+half: Abstand = volle Breite
	var width: float = surf.verts[0].distance_to(surf.verts[1])
	assert_almost_eq(width, half * 2.0, EPS, "Bandbreite.")
	var y_want: float = profile.world_y_at(0.0) + RoadRibbon.Y_OFFSET
	assert_almost_eq(surf.verts[0].y, y_want, EPS, "Bandhöhe ist nicht Profil + Y_OFFSET.")


## Feldweg bekommt erdfarbenes Band (TRAIL), Landstraße Asphalt.
func test_track_uses_earth_color() -> void:
	var track := _straight_profile(RoadPath.Kind.TRACK)
	var surf := RoadRibbon.asphalt(track.path, track, RoadBuilderRegion._asphalt_color(track.path))
	assert_eq(surf.colors[0], NeonPalette.TRAIL, "Feldweg ist nicht erdfarben.")
	var country := _straight_profile(RoadPath.Kind.COUNTRY)
	var surf2 := RoadRibbon.asphalt(
		country.path, country, RoadBuilderRegion._asphalt_color(country.path)
	)
	assert_eq(surf2.colors[0], NeonPalette.ASPHALT, "Landstraße ist nicht Asphalt.")


## Markierung: 6 Striche bei 100 m mit 6/12, durchgezogen bei dash <= 0.
func test_marking_dash_and_continuous() -> void:
	var profile := _straight_profile()
	var dashed := RoadRibbon.marking(
		profile.path, profile, 0.0, 0.3, 6.0, 12.0, NeonPalette.MARKING_WHITE
	)
	assert_eq(dashed.verts.size() / 4, 6, "Strichzahl 6/12 bei 100 m.")
	var solid := RoadRibbon.marking(
		profile.path, profile, 0.0, 0.3, 0.0, 0.0, NeonPalette.MARKING_WHITE
	)
	assert_eq(solid.verts.size() / 4, 1, "Durchgezogen ist ein Streifen.")


## Brücken auf der Steilwandstraße (Nordbrücke): Geländer oben, Pfeiler bis zum Boden.
func test_bridge_props_reach_ground() -> void:
	var roads := RegionRoads.build(_data, _field, _uses)
	var profile: RoadProfile = null
	for cand: RoadProfile in roads.profiles:
		if cand.path.name == &"Steilwandstraße":
			profile = cand
	assert_true(profile != null, "Steilwandstraße fehlt.")
	var boxes := RoadRibbon.bridge_props(profile.path, profile, _field)
	assert_true(boxes.size() > 0, "keine Brücken-Kisten.")
	var bridge_s := -1.0
	for i: int in range(profile.sample_count()):
		if profile.is_bridge_at(float(i) * RoadProfile.SAMPLE_STEP):
			bridge_s = float(i) * RoadProfile.SAMPLE_STEP
			break
	assert_true(bridge_s >= 0.0, "keine Brücke im Profil.")
	var p := profile.path.point_at(bridge_s)
	var deck := profile.world_y_at(bridge_s)
	var ground := _field.world_y(p.x, p.z)
	var top_ok := 0
	var bottom_ok := 0
	for box: AABB in boxes:
		var top: float = box.position.y + box.size.y
		var bottom: float = box.position.y
		if top <= deck + RoadRibbon.RAIL_H + 0.2:
			top_ok += 1
		if bottom <= ground + 0.6 and top >= deck - 0.5:
			bottom_ok += 1
	assert_true(top_ok > 0, "keine Kiste auf Deck-Höhe.")
	assert_true(bottom_ok > 0, "kein Pfeiler reicht bis zum Boden.")
