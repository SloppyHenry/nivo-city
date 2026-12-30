extends "res://tests/test_case.gd"
## Tests lightning and thunder: delay by distance, no thunder cut off, same strikes for all.

const STORM := {"manuell": {"lage": "gewitter", "ab": 0.0, "bis": -1.0}}


func _strike(meters: float, seed_value := 1) -> Dictionary:
	return {
		"ort": Vector2(meters, 0.0),
		"staerke": 1.0,
		"entfernung": meters,
		"verzoegerung": meters / 343.0,
		"helligkeit": 0.5,
		"keim": seed_value,
	}


func test_delay_follows_the_distance() -> void:
	var ear := Vector2(300.0, -200.0)
	var seen := WeatherSettings.strikes(600.0, 1200.0, STORM, ear)
	assert_true(seen.size() > 50, "Es blitzt im Gewitter.")
	for s: Dictionary in seen:
		var far := ear.distance_to(s["ort"])
		assert_almost_eq(float(s["entfernung"]), far, 0.5)
		assert_true(float(s["helligkeit"]) > 0.0 and float(s["helligkeit"]) <= 1.0)
	var one: Dictionary = seen[0]
	var end := 600.0
	while WeatherSettings.strikes(600.0, end, STORM, ear).is_empty():
		end += 0.01
	one = WeatherSettings.strikes(600.0, end, STORM, ear)[0]
	assert_almost_eq(float(one["verzoegerung"]), float(one["entfernung"]) / 343.0, 0.02)


func test_every_strike_once_even_if_the_clock_steps_back() -> void:
	var lightning := Lightning.new()
	var n := 0
	var t := 600.0
	for i in 6000:
		n += lightning.advance(t, STORM, Vector3.ZERO).size()
		t += 0.05 if i % 50 != 0 else -0.1
	var last := lightning._seen
	assert_eq(n, WeatherSettings.strikes(600.0, last, STORM, Vector2.ZERO).size())
	assert_true(lightning.advance(t + 500.0, STORM, Vector3.ZERO).is_empty(), "Sprung der Uhr.")


func test_thunder_waits_for_the_sound() -> void:
	var thunder := Thunder.new()
	thunder.add_strike(_strike(1715.0))
	thunder._process(4.9)
	assert_eq(thunder.rolling(), 0, "Noch unterwegs.")
	thunder._mixer.wait_all()
	thunder._process(0.2)
	assert_eq(thunder.rolling(), 1, "Nach fünf Sekunden da.")
	thunder.free()


func test_no_thunder_is_cut_off() -> void:
	var thunder := Thunder.new()
	var streams: Array[AudioStream] = []
	for i in Thunder.VOICES + 3:
		thunder.add_strike(_strike(10.0, i))
		thunder._mixer.wait_all()
		thunder._process(0.1)
		if i == Thunder.VOICES - 1:
			for voice: AudioStreamPlayer3D in thunder._voices:
				streams.append(voice.stream)
	assert_eq(thunder.rolling(), Thunder.VOICES, "Feste Obergrenze.")
	for i in Thunder.VOICES:
		assert_eq(thunder._voices[i].stream, streams[i], "Keiner wird ersetzt.")
	thunder._process(60.0)
	assert_eq(thunder.rolling(), 0, "Alle klingen aus.")
	thunder.free()


func test_walls_dampen_a_rolling_thunder() -> void:
	var thunder := Thunder.new()
	thunder.add_strike(_strike(10.0))
	thunder._mixer.wait_all()
	thunder._process(0.1)
	var open: float = thunder._voices[0].volume_db
	thunder.outside = 0.0
	thunder._process(0.1)
	assert_almost_eq(thunder._voices[0].volume_db, open + Thunder.WALLS_DB, 0.01)
	thunder.free()


func test_every_thunder_is_mixed_anew() -> void:
	var mixer := ThunderMixer.new()
	var near := mixer.order(_strike(200.0, 1))
	var other := mixer.order(_strike(200.0, 2))
	mixer.wait_all()
	assert_true(mixer.is_done(near) and mixer.is_done(other))
	var a := mixer.collect(near)
	var b := mixer.collect(other)
	assert_true(a != null and b != null, "Beide gemischt.")
	assert_true(a.get_length() > 6.0, "Lang genug zum Ausrollen.")
	assert_true(a.data != b.data, "Kein Donner wie der andere.")


func test_blocks_are_raw_mono() -> void:
	for path: String in ThunderMixer.block_paths():
		var block := load(path) as AudioStreamWAV
		assert_true(block != null, path)
		if block != null:
			assert_eq(block.format, AudioStreamWAV.FORMAT_16_BITS, path)
			assert_false(block.stereo, path)
			assert_eq(block.mix_rate, 22050, path)
