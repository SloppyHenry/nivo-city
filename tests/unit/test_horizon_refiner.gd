extends "res://tests/test_case.gd"
## Die feine Horizont-Mesh: Bau erst beim ersten Tausch, danach genau ein Tausch.

const MAP_PATH := "res://resources/world/world_map.json"
## Längste Wartezeit auf den Hintergrund-Bau in Millisekunden.
const TIMEOUT_MS := 20000


## Vorbereiten startet nichts; der erste Aufruf startet, ein späterer tauscht die Mesh.
func test_swap_after_background_build() -> void:
	var field := HeightField.load_file()
	var uses := LandUseMap.from_map(WorldMapData.load_file(MAP_PATH))
	var refiner := HorizonRefiner.new()
	refiner.prepare(field, uses, Vector2(2000.0, -2000.0), Vector2(2640.0, -1360.0), 2.0)
	assert_eq(refiner.take(), null, "vor dem Start gibt es schon ein Ergebnis")
	var target := MeshInstance3D.new()
	assert_false(refiner.swap_into(target), "der erste Aufruf tauscht schon")
	var start := Time.get_ticks_msec()
	var swapped := false
	while not swapped and Time.get_ticks_msec() - start < TIMEOUT_MS:
		swapped = refiner.swap_into(target)
		OS.delay_msec(10)
	assert_true(swapped, "die feine Mesh kam nicht rechtzeitig")
	var verts: PackedVector3Array = (target.mesh as ArrayMesh).surface_get_arrays(0)[
		Mesh.ARRAY_VERTEX
	]
	var cells := int(640.0 / HorizonRefiner.FINE_STEP)
	assert_eq(verts.size(), 6 * cells * cells, "Eckpunkt-Zahl der feinen Mesh (16 x 16 Zellen)")
	assert_false(refiner.swap_into(target), "zweiter Tausch ohne neuen Bau")
	target.free()
