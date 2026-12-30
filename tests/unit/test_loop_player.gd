extends "res://tests/test_case.gd"
## Tests for LoopPlayer: loop lengths and unchanged resource cache.


## A WAV with [frames] frames, optionally stereo; 16-bit as the default format.
func _wav(frames: int, stereo: bool, format: int = LoopPlayer.FORMAT_PCM_16) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = format
	wav.stereo = stereo
	var channels: int = 2 if stereo else 1
	var bytes: int = frames * (2 if format == LoopPlayer.FORMAT_PCM_16 else 1) * channels
	var data := PackedByteArray()
	data.resize(bytes)
	wav.data = data
	return wav


## With 16-bit mono the frame count is exactly the data size divided by 2.
func test_frame_count_pcm_mono() -> void:
	assert_eq(LoopPlayer.frame_count(_wav(1000, false)), 1000, "Rahmenzahl mono 16-Bit.")


## With 16-bit stereo two bytes per channel make one frame.
func test_frame_count_pcm_stereo() -> void:
	assert_eq(LoopPlayer.frame_count(_wav(800, true)), 800, "Rahmenzahl stereo 16-Bit.")


## 8-bit PCM uses one byte per channel.
func test_frame_count_pcm_8_bit() -> void:
	var wav := _wav(600, false, LoopPlayer.FORMAT_PCM_8)
	assert_eq(LoopPlayer.frame_count(wav), 600, "Rahmenzahl 8-Bit mono.")


## Compressed files count frames at their own rate, not at a fixed one.
func test_frame_count_compressed_uses_own_rate() -> void:
	for rate: int in [22050, 44100]:
		var wav := _wav(1000, false, LoopPlayer.FORMAT_IMA_ADPCM)
		wav.mix_rate = rate
		assert_eq(LoopPlayer.frame_count(wav), 2000, "4 Bit je Wert bei %d Hz." % rate)


## No loop of the game ends behind its last frame: Godot would stop it there for good.
func test_game_loops_end_inside_the_file() -> void:
	var paths: Array[String] = DistrictAmbience.LAYERS.duplicate()
	paths.append_array([SoundPaths.RAIN, SoundPaths.WIND, SoundPaths.ENGINE])
	for path: String in paths:
		var wav := load(path) as AudioStreamWAV
		var real := wav.get_length() * wav.mix_rate
		assert_almost_eq(float(LoopPlayer.frame_count(wav)), real, 1.0, path)


## A compressed file at half the usual rate still plays after more than one round.
func test_compressed_loop_goes_round() -> void:
	var player := LoopPlayer.new()
	player.start_loop(SoundPaths.AMB_RESIDENTIAL, &"Ambience", -60.0)
	var wav := player.stream as AudioStreamWAV
	assert_eq(int(wav.format), LoopPlayer.FORMAT_QOA, "Komprimierte Datei.")
	assert_eq(wav.mix_rate, 22050, "Datei mit halber Rate.")
	var voice := wav.instantiate_playback()
	voice.start(wav.get_length() - 0.1)
	var last := PackedVector2Array()
	for _i: int in 20:
		last = voice.mix_audio(1.0, 4096)
	assert_eq(last.size(), 4096, "Klingt nach der Naht weiter.")
	assert_true(voice.is_playing(), "Läuft in der nächsten Runde.")
	player.free()


## The loaded resource stays unchanged; the player gets a copy.
func test_start_loop_does_not_mutate_cache() -> void:
	var player := LoopPlayer.new()
	player.start_loop(SoundPaths.ENGINE, &"SFX", SoundPaths.ENGINE_DB)
	var cached: AudioStreamWAV = load(SoundPaths.ENGINE) as AudioStreamWAV
	assert_true(player.stream != cached, "Der Spieler spielt eine Kopie.")
	var copy: AudioStreamWAV = player.stream as AudioStreamWAV
	assert_eq(copy.loop_mode, AudioStreamWAV.LOOP_FORWARD, "Kopie hat die Schleife.")
	assert_eq(cached.loop_mode, AudioStreamWAV.LOOP_DISABLED, "Cache bleibt ohne Schleife.")
	assert_eq(copy.loop_end, LoopPlayer.frame_count(cached), "loop_end = volle Rahmen.")
	player.free()


## A missing file is reported and doesn't start.
func test_missing_file_warns() -> void:
	var player := LoopPlayer.new()
	player.start_loop("res://assets/audio/sfx/fehlt.wav", &"SFX", 0.0)
	assert_true(player.stream == null, "Kein Stream bei fehlender Datei.")
	player.free()
