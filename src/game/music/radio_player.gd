class_name RadioPlayer
extends Node
## Plays the player's radio or music list on the PC ([member ClientState.music]): fetches the
## track ([MusicCache]) and starts it at the position the server reports. Playback only; what
## plays is decided in Rust (`musik.rs`): the radio in a vehicle and in the own home, on foot
## only with headphones on (started on the phone), quiet fitting music in public buildings.
## Silent while the phone plays or the music is paused;
## without radio the built-in music of [SceneRouter] keeps playing.
## It never stays silent by itself: a track that cannot be fetched is skipped (own list) or tried
## again (live radio), and when a track ended without a next one it asks the server again.

## Something should sound but nothing does: ask the server for the current state.
signal state_wanted
## The running track cannot be fetched: go on with the next one.
signal skip_wanted

## Further apart than this (ms), the running track is moved to the reported position.
const DRIFT_MS := 1500
const NOTE_SECONDS := 6.0
## The music of a public building plays this much quieter (dB).
const BACKGROUND_DB := -8.0
## Next to an organ or piano somebody plays, the background steps back this far (dB), so fast (dB/s).
const DUCK_DB := -45.0
const DUCK_SPEED := 45.0
## Silent for this long although something should sound: [signal state_wanted].
const SILENCE_SECONDS := 3.0
## Pause between two attempts while the music server cannot be reached.
const OFFLINE_SECONDS := 20.0
## This many tracks are skipped in a row before only waiting helps.
const MAX_SKIPS := 3

## The own figure, for the headphones; null without one.
var modes: PlayerModeSwitch

var _cache := MusicCache.new()
var _player := AudioStreamPlayer.new()
var _note := HudToast.new("MusikHinweis")
## The view being played; {} = none.
var _music: Dictionary = {}
var _url: String = ""
## Loudness without [constant DUCK_DB].
var _level_db := 0.0
## Seconds of silence although something should sound; negative = wait longer.
var _silent: float = 0.0
var _skips: int = 0
## What is playing: the own music view or the building's `hintergrund`; {} = nothing.
var _playing: Dictionary = {}


## The radio for the world: plays what [param client] reports, a note on the [param hud].
static func wire(hud: Node, client: GameClient) -> void:
	if not MusicRules.available():
		return
	var radio := RadioPlayer.new()
	radio.name = "RadioPlayer"
	hud.add_child(radio)
	client.state_changed.connect(radio.show_state)
	var ask := func(wish: Dictionary) -> void:
		client.request(
			func(id: int, player: String) -> Dictionary:
				return MusicMessage.change(id, player, wish)
		)
	# Setting the same volume changes nothing, but the answer is the current state.
	radio.state_wanted.connect(
		func() -> void:
			var level := int(client.state.music.get("lautstaerke", 80))
			ask.call({"aktion": "lautstaerke", "wert": level})
	)
	radio.skip_wanted.connect(func() -> void: ask.call({"aktion": "weiter"}))
	var dial := RadioDial.new()
	dial.name = "RadioDial"
	hud.add_child(dial)
	client.state_changed.connect(
		func(state: ClientState) -> void:
			dial.stereo = MusicRules.stereo(state.car_plan)
			dial.show_music(state.music)
	)
	dial.loud_wanted.connect(func(on: bool) -> void: ask.call({"aktion": "laut", "an": on}))
	dial.tune.connect(
		func(station: String) -> void:
			if RadioDial.is_room_radio(client.state.music):
				var home := hud.get_parent().get_node_or_null("InteriorGame") as InteriorGame
				var owner := home.home.owner_id if home != null else ""
				client.request(
					func(id: int, player: String) -> Dictionary:
						return HomeMessage.use_piece(id, player, owner, "", station)
				)
			else:
				ask.call({"aktion": "sender", "sender": station, "modus": "radio"})
	)
	radio.modes = hud.get_parent().get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch


func _ready() -> void:
	_player.bus = &"Music"
	add_child(_player)
	add_child(_cache)
	_cache.fetched.connect(_on_track_ready)
	add_child(_note)


func _process(delta: float) -> void:
	# The figure may appear after the first state (loading, switching modes).
	if not _music.is_empty():
		_wear(_headphones(), false)
	_watch_silence(delta)
	var aim := _level_db + (DUCK_DB if InstrumentVoice.plays_near() else 0.0)
	_player.volume_db = move_toward(_player.volume_db, aim, DUCK_SPEED * delta)


func _exit_tree() -> void:
	_player.stop()
	SceneRouter.set_menu_music(true)


func show_state(state: ClientState) -> void:
	var music := state.music
	if music.is_empty() or music.hash() == _music.hash():
		return
	var first := _music.is_empty()
	_music = music
	SceneRouter.set_menu_music(false)
	_wear(_headphones(), not first)
	var source := _source()
	var was := str((_playing.get("laeuft", {}) as Dictionary).get("id", ""))
	_playing = source
	if source.is_empty():
		_player.stop()
		return
	var level := maxf(int(music["lautstaerke"]) / 100.0, 0.001)
	var quiet := BACKGROUND_DB if source.has("sender") else 0.0
	_level_db = SoundPaths.MUSIC_DB + linear_to_db(level) + quiet
	if not InstrumentVoice.plays_near():
		_player.volume_db = _level_db
	var url := str(source["url"])
	if url != _url or not _player.playing:
		_url = url
		_cache.fetch(url)
	elif absi(_position_ms() - int(_player.get_playback_position() * 1000.0)) > DRIFT_MS:
		_play_at_position()
	if str((source.get("laeuft", {}) as Dictionary).get("id", "")) != was:
		_show_note()


## What sounds on this PC ({} = nothing): the own music where it is heard (vehicle, own home,
## headphones: `hoerbar`), otherwise the quiet music of a public building (`hintergrund`).
## Both decided in `musik.rs`.
func _source() -> Dictionary:
	if bool(_music.get("hoerbar", false)) and _music.has("url"):
		return _music
	return _music.get("hintergrund", {})


## The house whose music is heard, "" if it is none.
func house() -> String:
	if not _player.playing or not _playing.has("sender") or bool(_music.get("hoerbar", false)):
		return ""
	return str(_music.get("ort", ""))


## Plays through the bus [param bus] ([HallSound]).
func use_bus(bus: StringName) -> void:
	if _player.bus != bus:
		_player.bus = bus


## Position (ms) at which the track [param title] is heard right now; -1 if it isn't playing.
func heard_ms(title: String) -> int:
	if (
		not _player.playing
		or str((_playing.get("laeuft", {}) as Dictionary).get("id", "")) != title
	):
		return -1
	var at := _player.get_playback_position() + AudioServer.get_time_since_last_mix()
	return maxi(int((at - AudioServer.get_output_latency()) * 1000.0), 0)


## Position of the playing track now, counted from when the report arrived.
func _position_ms() -> int:
	var waited := Time.get_ticks_msec() - int(_music.get("empfangen_ms", Time.get_ticks_msec()))
	return int(_playing.get("position_ms", 0)) + maxi(waited, 0)


func _on_track_ready(url: String, path: String) -> void:
	if url != _url or _playing.is_empty():
		return
	var stream: AudioStreamMP3 = null
	if not path.is_empty():
		stream = AudioStreamMP3.load_from_file(path)
		if stream == null:
			DirAccess.remove_absolute(path)
	if stream == null:
		_on_track_missing()
		return
	_skips = 0
	SceneRouter.set_menu_music(false)
	_player.stream = stream
	_play_at_position()


## Joins the track where the server is. Past its end nothing starts: the next one is due.
func _play_at_position() -> void:
	var at := _position_ms() / 1000.0
	if at < _player.stream.get_length():
		_player.play(at)
	else:
		_player.stop()


## The track cannot be fetched: the built-in music fills in, the own list goes on with the next
## track, live radio is tried again later.
func _on_track_missing() -> void:
	_player.stop()
	SceneRouter.set_menu_music(true)
	var own_list := _playing.has("modus") and str(_playing["modus"]) != "radio"
	if own_list and _skips < MAX_SKIPS:
		_skips += 1
		_silent = 0.0
		_say("♪ Titel nicht erreichbar, weiter mit dem nächsten")
		skip_wanted.emit()
		return
	_silent = SILENCE_SECONDS - OFFLINE_SECONDS
	_say("♪ Musik gerade nicht erreichbar, neuer Versuch folgt")


## Asks for the state when something should sound but nothing plays or loads.
func _watch_silence(delta: float) -> void:
	if _playing.is_empty() or _player.playing or _cache.is_busy():
		_silent = minf(_silent, 0.0)
		return
	_silent += delta
	if _silent >= SILENCE_SECONDS:
		_silent = 0.0
		state_wanted.emit()


func _show_note() -> void:
	var track: Dictionary = _playing.get("laeuft", {})
	# In a vehicle the radio dial ([RadioDial]) shows it; at home no note at all.
	if track.is_empty() or str(_music.get("ort", "")) in ["fahrzeug", "wohnung"]:
		return
	var station := str(_playing.get("sender_name", ""))
	_say("♪ %s – %s   (%s)" % [track.get("titel", ""), track.get("kuenstler", ""), station])


func _say(text: String) -> void:
	_note.say(text, NOTE_SECONDS)


## Whether the figure wears headphones now (`musik.rs`); older servers only send the wish.
func _headphones() -> bool:
	return bool(_music.get("traegt_kopfhoerer", _music.get("kopfhoerer", false)))


## The own figure puts the headphones on or takes them off (animated after the first state).
func _wear(on: bool, animate: bool) -> void:
	if modes != null and modes.avatar != null and modes.avatar.body != null:
		modes.avatar.body.headphones.wear(on, animate)
