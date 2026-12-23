class_name NightMusic
extends Node3D
## The music of the nearest open pub or club as heard from outside: the same live programme
## as inside ([MusicDesk]), from the front of the house, muffled by walls and door. Open-air
## bars and the ship sound clear. Silent indoors and while the own music is heard.

const BUS := &"NachtDraussen"
## Heard up to here (m); quieter than this far away it has faded out.
const REACH := 45.0
const TICK_S := 1.0
const FADE_DB_S := 24.0
const SILENT_DB := -60.0
const LEVEL_DB := -4.0
## What a wall lets through (Hz), and the open air.
const MUFFLED_HZ := 520.0
const OPEN_HZ := 9000.0
const OPEN_AIR: PackedStringArray = ["nachtleben/strandbar", PartyShip.MODEL]
## Off by more than this (ms), the track jumps to the common position.
const DRIFT_MS := 1500

var life: NightLife
var client: GameClient
var _player := AudioStreamPlayer3D.new()
var _cache := MusicCache.new()
var _low := AudioEffectLowPassFilter.new()
var _idle: Dictionary = {}
var _venue: NightVenues.Venue
var _url := ""
var _until := 0.0


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, &"Music")
	var bus := AudioServer.get_bus_index(BUS)
	while AudioServer.get_bus_effect_count(bus) > 0:
		AudioServer.remove_bus_effect(bus, 0)
	AudioServer.add_bus_effect(bus, _low)
	_player.bus = BUS
	_player.max_distance = REACH
	_player.unit_size = 9.0
	_player.volume_db = SILENT_DB
	add_child(_player)
	add_child(_cache)
	_cache.fetched.connect(_on_track)
	_idle = MusicRules.sanitize({})


func _process(delta: float) -> void:
	_until -= delta
	if _until <= 0.0:
		_until = TICK_S
		_choose()
	var loud := SILENT_DB
	if _venue != null and not InstrumentVoice.plays_near():
		var part := maxf(int(client.state.music.get("lautstaerke", 80)) / 100.0, 0.001)
		loud = SoundPaths.MUSIC_DB + LEVEL_DB + linear_to_db(part)
	_player.volume_db = move_toward(_player.volume_db, loud, FADE_DB_S * delta)
	if _venue == null and _player.playing and _player.volume_db <= SILENT_DB:
		_player.stop()


## The house heard from [param ear]: the nearest open one within reach; null for none.
static func heard(venues: NightVenues, ear: Vector3, hours: float) -> NightVenues.Venue:
	var best: NightVenues.Venue = null
	var best_d := REACH
	for v: NightVenues.Venue in venues.near(Vector2(ear.x, ear.z), REACH):
		var d := v.at.distance_to(Vector2(ear.x, ear.z))
		if d < best_d and not v is HouseSeats and v.open(hours) > 0.0:
			best_d = d
			best = v
	return best


func _choose() -> void:
	var cam := get_viewport().get_camera_3d()
	var own := bool(client.state.music.get("hoerbar", false))
	var next: NightVenues.Venue = null
	if cam != null and not own and client.place.is_empty() and MusicRules.available():
		next = heard(life.venues, cam.global_position, life.hours.call())
	if next == null:
		_venue = null
		return
	if next != _venue:
		_player.stop()
		_url = ""
		_venue = next
		_low.cutoff_hz = OPEN_HZ if next.model in OPEN_AIR else MUFFLED_HZ
		var front := BuildingAssets.rect(next.model).position.y
		_player.global_position = next.xf * Vector3(0.0, 2.0, front)
	var now := _programme()
	var url := str(now.get("url", ""))
	if url != _url:
		_url = url
		if not url.is_empty():
			_cache.fetch(url)
	elif _player.playing:
		var off := int(now["position_ms"]) - int(_player.get_playback_position() * 1000.0)
		if absi(off) > DRIFT_MS:
			_player.seek(int(now["position_ms"]) / 1000.0)


## What the house plays at this moment ([method MusicRules.view]).
func _programme() -> Dictionary:
	var music := client.state.music
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	if music.has("jetzt_ms") and music.has("empfangen_ms"):
		now = int(music["jetzt_ms"]) + Time.get_ticks_msec() - int(music["empfangen_ms"])
	return MusicRules.view(_idle, now, _venue.id).get("hintergrund", {})


func _on_track(url: String, path: String) -> void:
	if _venue == null or url != _url or path.is_empty():
		return
	var stream := AudioStreamMP3.load_from_file(path)
	var at := int(_programme().get("position_ms", 0)) / 1000.0
	if stream != null and at < stream.get_length():
		_player.stream = stream
		_player.play(at)
