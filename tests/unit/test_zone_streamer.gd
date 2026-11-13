extends "res://tests/test_case.gd"
## Tests für ZoneStreamer (reine Sicht-Entscheidung) und ZoneChunk.

const RADIUS := 320.0
const CAMERA_DIAG := 282.843
const EPS := 0.001


func test_chunk_starts_visible_and_flags_default() -> void:
	var chunk := ZoneChunk.new()
	chunk.origin = Vector2(100.0, -100.0)
	assert_true(chunk.visible, "Ein Chunk ist anfangs sichtbar.")
	assert_false(chunk.always_visible, "Der Standardchunk ist nicht immer sichtbar.")
	assert_eq(chunk.zone, ZoneMap.Zone.RURAL, "Ohne Zone ist ein Chunk Land.")
	chunk.free()


func test_chunk_set_active() -> void:
	var chunk := ZoneChunk.new()
	chunk.set_active(false)
	assert_false(chunk.visible, "Ausblendung setzt die Sichtbarkeit.")
	chunk.free()


func test_near_chunks_show() -> void:
	assert_true(
		ZoneStreamer.should_show(Vector2(0.0, 0.0), Vector2(0.0, 120.0), RADIUS),
		"Ein Chunk nah an der Kamera bleibt sichtbar."
	)
	assert_true(
		ZoneStreamer.should_show(Vector2(300.0, 0.0), Vector2(0.0, 0.0), RADIUS),
		"Genau im Radius ist noch sichtbar."
	)


func test_far_chunks_hide() -> void:
	assert_false(
		ZoneStreamer.should_show(Vector2(0.0, 321.0), Vector2(0.0, 0.0), RADIUS),
		"Ein Chunk jenseits des Radius' wird ausgeblendet."
	)
	assert_false(
		ZoneStreamer.should_show(Vector2(-400.0, 400.0), Vector2(0.0, 0.0), RADIUS),
		"Diagonal weit weg wird ausgeblendet."
	)


func test_radius_measures_camera_distance_to_chunk_center() -> void:
	var camera := Vector2(200.0, 200.0)
	assert_almost_eq(camera.length(), CAMERA_DIAG, EPS, "Kameraabstand zur Kartenmitte.")
	assert_true(
		ZoneStreamer.should_show(Vector2.ZERO, camera, RADIUS),
		"Die Kartenmitte ist von dieser Kamera noch innerhalb des Radius'."
	)
