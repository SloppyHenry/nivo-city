class_name CarStereoVoice
extends AudioStreamPlayer3D
## One foreign car stereo that sounds ([CarStereo]): its own bus with a bass boost and the filter
## for walls, below the common bus [constant MIX] with the volume from the settings.

const MIX := &"AutoMusik"

## Track id -> URL, from the catalog.
static var _urls: Dictionary = {}

## Whose car it is; "" = free.
var player_id := ""
var _music: Dictionary = {}
var _url := ""
var _cache := MusicCache.new()
var _low := AudioEffectLowPassFilter.new()
var _bass := AudioEffectLowShelfFilter.new()
## Server clock minus the own one (ms).
var _clock := 0
var _quiet := 0.0


func setup(index: int) -> void:
	_bus(MIX, &"Master")
	bus = StringName("%s%d" % [MIX, index + 1])
	var at := _bus(bus, MIX)
	_bass.cutoff_hz = CarStereo.BASS_HZ
	_low.cutoff_hz = CarStereo.OPEN.x
	for effect: AudioEffect in [_bass, _low]:
		AudioServer.add_bus_effect(at, effect)
	volume_db = CarStereo.SILENT_DB
	add_child(_cache)
	_cache.fetched.connect(_on_track)


## Index of bus [param name] into [param target]; made if missing, without effects.
static func _bus(name: StringName, target: StringName) -> int:
	var at := AudioServer.get_bus_index(name)
	if at < 0:
		AudioServer.add_bus()
		at = AudioServer.bus_count - 1
		AudioServer.set_bus_name(at, name)
		AudioServer.set_bus_send(at, target)
	while AudioServer.get_bus_effect_count(at) > 0:
		AudioServer.remove_bus_effect(at, 0)
	return at


## Plays [param music] where it is at [param now_ms] of the server.
func tune(music: Dictionary, now_ms: int) -> void:
	_clock = now_ms - Time.get_ticks_msec()
	var other := str(music["titel"]) != str(_music.get("titel", ""))
	_music = music
	max_distance = CarStereo.reach_of(music)
	unit_size = max_distance * 0.25
	_bass.gain = CarStereo.BASS[clampi(int(music["stufe"]), 0, CarStereo.BASS.size() - 1)]
	if other:
		stop()
		_url = _url_of(str(music["titel"]))
		if not _url.is_empty():
			_cache.fetch(_url)
	elif (
		playing
		and absi(_position_ms() - int(get_playback_position() * 1000.0)) > CarStereo.DRIFT_MS
	):
		_start()


## Glides to the wall [param wall] ([method CarStereo.wall_between]) and loudness.
func advance(delta: float, wall: Vector2, quiet: float) -> void:
	_quiet = quiet + wall.y
	var part := maxf(float(_music.get("laut", 0)) / 100.0, 0.001)
	var aim := SoundPaths.MUSIC_DB + CarStereo.LEVEL_DB + linear_to_db(part) + _quiet
	volume_db = move_toward(volume_db, aim, CarStereo.FADE_DB_S * delta)
	var k := 1.0 - exp(-CarStereo.FADE_HZ * delta)
	_low.cutoff_hz = lerpf(_low.cutoff_hz, wall.x, k)


## Silent and free for another car.
func release() -> void:
	if player_id.is_empty():
		return
	player_id = ""
	_music = {}
	_url = ""
	volume_db = CarStereo.SILENT_DB
	stop()


func _position_ms() -> int:
	return Time.get_ticks_msec() + _clock - int(_music.get("beginn_ms", 0))


func _on_track(url: String, path: String) -> void:
	if url != _url or path.is_empty():
		return
	stream = AudioStreamMP3.load_from_file(path)
	if stream != null:
		_start()


func _start() -> void:
	var at := _position_ms() / 1000.0
	if at >= 0.0 and at < stream.get_length():
		play(at)
	else:
		stop()


static func _url_of(title: String) -> String:
	if _urls.is_empty():
		var catalog := MusicRules.catalog()
		for t: Dictionary in catalog.get("titel", []):
			_urls[str(t["id"])] = str(catalog["basis_url"]) + str(t["datei"])
	return _urls.get(title, "")
