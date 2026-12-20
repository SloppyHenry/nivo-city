class_name RadioPlayer
extends Node
## Plays the player's radio or music list on the PC ([member ClientState.music]): fetches the
## track ([MusicCache]) and starts it at the position the server reports. Playback only; what
## plays is decided in Rust (`musik.rs`): the radio in a vehicle and in the own home, on foot
## only with headphones on (started on the phone), quiet fitting music in public buildings.
## Silent while the phone plays or the music is paused;
## without radio the built-in music of [SceneRouter] keeps playing.

## Further apart than this (ms), the running track is moved to the reported position.
const DRIFT_MS := 1500
const NOTE_SECONDS := 6.0
const FADE_SECONDS := 0.6
## The music of a public building plays this much quieter (dB).
const BACKGROUND_DB := -8.0

## The own figure, for the headphones; null without one.
var modes: PlayerModeSwitch

var _cache := MusicCache.new()
var _player := AudioStreamPlayer.new()
var _note := Label.new()
var _note_left: float = 0.0
## The view being played; {} = none.
var _music: Dictionary = {}
var _url: String = ""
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
	var dial := RadioDial.new()
	dial.name = "RadioDial"
	hud.add_child(dial)
	client.state_changed.connect(func(state: ClientState) -> void: dial.show_music(state.music))
	dial.tune.connect(
		func(station: String) -> void:
			var wish := {"aktion": "sender", "sender": station, "modus": "radio"}
			client.request(
				func(id: int, player: String) -> Dictionary:
					return MusicMessage.change(id, player, wish)
			)
	)
	radio.modes = hud.get_parent().get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch


func _ready() -> void:
	_player.bus = &"Music"
	add_child(_player)
	add_child(_cache)
	_cache.fetched.connect(_on_track_ready)
	_note.theme = UiTheme.build()
	_note.add_theme_color_override("font_color", NeonPalette.WINDOW_WARM)
	_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_note.position += Vector2(12.0, -40.0)
	_note.visible = false
	add_child(_note)


func _process(delta: float) -> void:
	# The figure may appear after the first state (loading, switching modes).
	if not _music.is_empty():
		_wear(bool(_music.get("kopfhoerer", false)), false)
	if _note_left > 0.0:
		_note_left -= delta
		_note.modulate.a = clampf(_note_left / FADE_SECONDS, 0.0, 1.0)
		_note.visible = _note_left > 0.0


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
	_wear(bool(music.get("kopfhoerer", false)), not first)
	var source := _source()
	var was := str((_playing.get("laeuft", {}) as Dictionary).get("id", ""))
	_playing = source
	if source.is_empty():
		_player.stop()
		return
	var level := maxf(int(music["lautstaerke"]) / 100.0, 0.001)
	var quiet := BACKGROUND_DB if source.has("sender") else 0.0
	_player.volume_db = SoundPaths.MUSIC_DB + linear_to_db(level) + quiet
	var url := str(source["url"])
	if url != _url or not _player.playing:
		_url = url
		_cache.fetch(url)
	elif absi(_position_ms() - int(_player.get_playback_position() * 1000.0)) > DRIFT_MS:
		_player.seek(_position_ms() / 1000.0)
	if str((source.get("laeuft", {}) as Dictionary).get("id", "")) != was:
		_show_note()


## What sounds on this PC ({} = nothing): the own music where it is heard (vehicle, own home,
## headphones: `hoerbar`), otherwise the quiet music of a public building (`hintergrund`).
## Both decided in `musik.rs`.
func _source() -> Dictionary:
	if bool(_music.get("hoerbar", false)) and _music.has("url"):
		return _music
	return _music.get("hintergrund", {})


## Position of the playing track now, counted from when the report arrived.
func _position_ms() -> int:
	var waited := Time.get_ticks_msec() - int(_music.get("empfangen_ms", Time.get_ticks_msec()))
	return int(_playing.get("position_ms", 0)) + maxi(waited, 0)


func _on_track_ready(url: String, path: String) -> void:
	if url != _url or _playing.is_empty():
		return
	if path.is_empty():
		# Offline or the music server is down: the built-in music fills in.
		SceneRouter.set_menu_music(true)
		return
	var stream := AudioStreamMP3.load_from_file(path)
	if stream == null:
		DirAccess.remove_absolute(path)
		SceneRouter.set_menu_music(true)
		return
	_player.stream = stream
	var at := _position_ms() / 1000.0
	_player.play(at if at < stream.get_length() - 1.0 else 0.0)


func _show_note() -> void:
	var track: Dictionary = _playing.get("laeuft", {})
	# In a vehicle the radio dial ([RadioDial]) shows it; at home no note at all.
	if track.is_empty() or str(_music.get("ort", "")) in ["fahrzeug", "wohnung"]:
		return
	var station := str(_playing.get("sender_name", ""))
	_note.text = "♪ %s – %s   (%s)" % [track.get("titel", ""), track.get("kuenstler", ""), station]
	_note_left = NOTE_SECONDS
	_note.modulate.a = 1.0
	_note.visible = true


## The own figure puts the headphones on or takes them off (animated after the first state).
func _wear(on: bool, animate: bool) -> void:
	if modes != null and modes.avatar != null and modes.avatar.body != null:
		modes.avatar.body.headphones.wear(on, animate)
