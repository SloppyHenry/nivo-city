extends "res://tests/test_case.gd"
## Tests the music of the buskers: every piece ends, none follows itself, rests in between.


func test_pieces_end_so_that_the_next_can_follow() -> void:
	assert_true(SoundPaths.BUSKER.size() >= 4, "Genug Abwechslung.")
	for path: String in SoundPaths.BUSKER:
		var piece := load(path) as AudioStreamOggVorbis
		assert_true(piece != null, "%s lädt." % path)
		if piece != null:
			assert_false(piece.loop, "%s läuft nicht als Schleife." % path)
			assert_true(piece.get_length() > 60.0, "%s ist ein ganzes Stück." % path)


func test_no_piece_twice_in_a_row() -> void:
	var last := ""
	for _i in 40:
		var next := BuskerMusic.other_than(last)
		assert_true(next != last, "Ein anderes Stück als zuvor.")
		last = next


func test_plays_and_rests() -> void:
	var music := BuskerMusic.new()
	music.call(&"_ready")  # the test runner has no running tree
	assert_eq(music.bus, &"SFX", "Hört auf den Effektregler.")
	assert_true(music.is_processing(), "Das erste Stück lädt.")
	music.call(&"_exit_tree")
	assert_false(music.is_processing(), "Aufgeräumt.")
	music.call(&"_on_finished")
	var rest: float = music.get(&"_rest")
	assert_true(rest >= BuskerMusic.REST_S.x and rest <= BuskerMusic.REST_S.y, "Pause.")
	music.call(&"_process", 1.0)
	assert_true(music.stream == null, "In der Pause bleibt es still.")
	music.call(&"_exit_tree")
	music.free()
