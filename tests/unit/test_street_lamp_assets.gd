extends "res://tests/test_case.gd"
## Tests für StreetLampAssets (A1.2): GLB-Masten je Art und Lichtpunkte
## aus den extras lichthoehe_m / ausleger_m.

## Toleranz beim Vergleich der Lichtpunkte.
const EPS: float = 0.01


## Alle drei GLB-Masten zeichnen ein Mesh mit Oberflächen.
func test_housing_meshes_built() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var mesh: ArrayMesh = StreetLampAssets.housing_mesh(kind)
		assert_true(mesh != null, "Mast-Mesh da für Art %d" % kind)
		assert_true(mesh.get_surface_count() > 0, "Oberflächen im Mast-Mesh %d" % kind)


## Lichthöhe je Art kommt aus dem extra lichthoehe_m des GLB (±1 cm).
func test_light_height_from_extras() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var inst: Node3D = load(StreetLampAssets.GLB_PATHS[kind]).instantiate()
		var height: float = float(GlbMeta.extras(inst).get("lichthoehe_m", 0.0))
		inst.free()
		var offsets: Array[Vector3] = StreetLampAssets.light_offsets(kind)
		assert_true(offsets.size() >= 1, "Mindestens ein Lichtpunkt für Art %d" % kind)
		for offset: Vector3 in offsets:
			assert_almost_eq(offset.y, height, EPS, "Lichthöhe = lichthoehe_m, Art %d" % kind)


## Strassenlaterne und alte Laterne haben einen Ausleger zur Seite -Z,
## die Doppellaterne zwei Lichtpunkte auf beiden Seiten (±ausleger_m).
func test_light_offsets_match_extras() -> void:
	var single: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.STANDARD)
	assert_eq(single.size(), 1, "Strassenlaterne: ein Lichtpunkt")
	assert_almost_eq(single[0].z, -1.6, EPS, "Ausleger 1.6 m auf -Z")
	var old: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.OLD)
	assert_eq(old.size(), 1, "Alte Laterne: ein Lichtpunkt")
	assert_almost_eq(old[0].z, 0.0, EPS, "Alte Laterne ohne Ausleger")
	assert_almost_eq(old[0].y, 4.0, EPS, "Alte Laterne lichthoehe_m 4.0")
	var double: Array[Vector3] = StreetLampAssets.light_offsets(LampLayout.Kind.DOUBLE)
	assert_eq(double.size(), 2, "Doppellaterne: zwei Lichtpunkte")
	assert_almost_eq(double[0].z, -double[1].z, EPS, "Mittelstreifen symmetrisch")
	assert_almost_eq(absf(double[0].z), 1.6, EPS, "Doppellaterne ausleger_m 1.6")


## Die Platzierung dreht den Ausleger (lokal -Z) in Richtung [facing].
func test_placement_points_arm_at_facing() -> void:
	var facing := Vector3(1.0, 0.0, 0.0)
	var placement := StreetLampAssets.glb_placement(Vector3.ZERO, facing)
	var offset: Vector3 = StreetLampAssets.light_offsets(LampLayout.Kind.STANDARD)[0]
	var world: Vector3 = placement * offset
	assert_almost_eq(world.x, -offset.z, EPS, "Ausleger zeigt auf +X (facing)")
	assert_almost_eq(world.z, offset.x, EPS, "kein Seitenversatz")
