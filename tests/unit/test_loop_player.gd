extends "res://tests/test_case.gd"
## Tests für LoopPlayer: Schleifen-Längen und unveränderter Ressourcen-Cache.


## Ein WAV mit [frames] Rahmen, optional stereo; 16-Bit als Standardformat.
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


## Bei 16-Bit mono ist die Rahmenzahl genau die Datengröße geteilt durch 2.
func test_frame_count_pcm_mono() -> void:
	assert_eq(LoopPlayer.frame_count(_wav(1000, false)), 1000, "Rahmenzahl mono 16-Bit.")


## Bei 16-Bit stereo sind zwei Bytes je Kanal ein Rahmen.
func test_frame_count_pcm_stereo() -> void:
	assert_eq(LoopPlayer.frame_count(_wav(800, true)), 800, "Rahmenzahl stereo 16-Bit.")


## 8-Bit-PCM nutzt ein Byte je Kanal.
func test_frame_count_pcm_8_bit() -> void:
	var wav := _wav(600, false, LoopPlayer.FORMAT_PCM_8)
	assert_eq(LoopPlayer.frame_count(wav), 600, "Rahmenzahl 8-Bit mono.")


## Bei komprimiertem Format (IMA_ADPCM) wird über die Länge gezählt, nicht über Bytes.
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


## Die geladene Ressource bleibt unverändert; der Spieler bekommt eine Kopie.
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


## Eine fehlende Datei wird gemeldet und startet nicht.
func test_missing_file_warns() -> void:
	var player := LoopPlayer.new()
	player.start_loop("res://assets/audio/sfx/fehlt.wav", &"SFX", 0.0)
	assert_true(player.stream == null, "Kein Stream bei fehlender Datei.")
	player.free()
