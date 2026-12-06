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


## With a compressed format (IMA_ADPCM) the length is counted, not the bytes.
func test_frame_count_adpcm_uses_length() -> void:
	var wav := _wav(44100, false, LoopPlayer.FORMAT_IMA_ADPCM)
	var data := PackedByteArray()
	data.resize(20000)
	wav.data = data
	var count: int = LoopPlayer.frame_count(wav)
	var by_length: int = int(roundf(wav.get_length() * LoopPlayer.MIX_RATE_HZ))
	assert_eq(count, by_length, "ADPCM-Rahmen über die Länge.")
	assert_false(
		count == data.size() / LoopPlayer.BYTES_PER_SAMPLE, "ADPCM wird nicht als 16 Bit gezählt."
	)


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
