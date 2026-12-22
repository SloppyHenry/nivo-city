extends "res://tests/test_case.gd"
## The radio never falls silent for good: failed downloads are tried again, a track that ended
## without a next one asks the server.

const URL := "http://127.0.0.1:9/none/track.mp3"

var _seen: Array[String] = []


func before_each() -> void:
	_seen.clear()


## The test runner has no running tree: ready by hand, every request fails at once.
func _cache() -> MusicCache:
	var cache := MusicCache.new()
	cache._ready()
	cache.fetched.connect(func(_url: String, path: String) -> void: _seen.append(path))
	return cache


func _radio() -> RadioPlayer:
	var radio := RadioPlayer.new()
	radio._ready()
	radio._cache._ready()
	return radio


func _state(url: String, mode: String) -> ClientState:
	var state := ClientState.new()
	state.music = {
		"hoerbar": true,
		"ort": "fahrzeug",
		"modus": mode,
		"lautstaerke": 80,
		"url": url,
		"position_ms": 1000,
		"laeuft": {"id": "x", "titel": "X", "kuenstler": "Y"},
	}
	return state


func test_a_failed_download_is_tried_again_before_giving_up() -> void:
	var cache := _cache()
	cache.fetch(URL)
	assert_eq(_seen.size(), 0, "one failure is not the end")
	cache._process(5.0)
	assert_eq(_seen.size(), 0, "nor two")
	cache._process(5.0)
	assert_eq(_seen, [""] as Array[String], "given up after the third")
	cache.free()


func test_a_stuck_download_counts_as_failed() -> void:
	var cache := _cache()
	cache._busy_url = URL
	cache._tries = MusicCache.TRIES
	cache._process(MusicCache.STALL_SECONDS - 1.0)
	assert_eq(_seen.size(), 0, "slow is fine")
	cache._process(2.0)
	assert_eq(_seen, [""] as Array[String], "no new byte for too long")
	cache.free()


func test_silence_asks_the_server_for_the_state() -> void:
	var radio := _radio()
	radio.state_wanted.connect(func() -> void: _seen.append("state"))
	radio.show_state(_state(URL, "radio"))
	radio._cache._finish("")
	radio._process(5.0)
	assert_eq(_seen.size(), 0, "an offline server is not asked at once")
	radio._process(20.0)
	assert_eq(_seen, ["state"] as Array[String])
	radio.free()


func test_the_own_list_goes_on_with_the_next_track() -> void:
	var radio := _radio()
	radio.skip_wanted.connect(func() -> void: _seen.append("skip"))
	for i in 5:
		radio.show_state(_state(URL + str(i), "liste"))
		radio._cache._finish("")
	assert_eq(_seen.size(), RadioPlayer.MAX_SKIPS, "not through the whole list while offline")
	assert_true(radio._note.visible, "and it says so")
	radio.free()
