class_name RadioPlayer
extends Node
## Plays the player's radio or music list on the PC ([member ClientState.music]): fetches the
## track ([MusicCache]) and starts it at the position the server reports. Playback only; what
## plays is decided in Rust (`musik.rs`): the car radio in a vehicle, on foot only with
## headphones on (started on the phone). Silent while the phone plays or the music is paused;
## without radio the built-in music of [SceneRouter] keeps playing.

## Further apart than this (ms), the running track is moved to the reported position.
const DRIFT_MS := 1500
const NOTE_SECONDS := 6.0
const FADE_SECONDS := 0.6

var _cache := MusicCache.new()
var _player := AudioStreamPlayer.new()
var _note := Label.new()
var _note_left: float = 0.0
## The view being played; {} = none.
var _music: Dictionary = {}
var _url: String = ""
## The note for the running track was shown since it became audible.
var _shown: bool = false


## The radio for the world: plays what [param client] reports, a note on the [param hud].
static func wire(hud: Node, client: GameClient) -> void:
	if not MusicRules.available():
		return
	var radio := RadioPlayer.new()
	radio.name = "RadioPlayer"
	hud.add_child(radio)
	client.state_changed.connect(radio.show_state)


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
	var was := str(_music.get("titel", ""))
	_music = music
	SceneRouter.set_menu_music(false)
	_player.volume_db = SoundPaths.MUSIC_DB + linear_to_db(maxf(int(music["lautstaerke"]) / 100.0, 0.001))
	if not _here():
		_player.stop()
		_shown = false
		return
	var url := str(music.get("url", ""))
	if url != _url or not _player.playing:
		_url = url
		_cache.fetch(url)
	elif absi(_position_ms() - int(_player.get_playback_position() * 1000.0)) > DRIFT_MS:
		_player.seek(_position_ms() / 1000.0)
	if str(music["titel"]) != was or not _shown:
		_shown = true
		_show_note()


## true while the music should sound on this PC: in a vehicle or with headphones on
## (`hoerbar`, decided in `musik.rs`).
func _here() -> bool:
	return bool(_music.get("hoerbar", false)) and _music.has("url")


## Position of the reported track now, counted from when the report arrived.
func _position_ms() -> int:
	var waited := Time.get_ticks_msec() - int(_music.get("empfangen_ms", Time.get_ticks_msec()))
	return int(_music.get("position_ms", 0)) + maxi(waited, 0)


func _on_track_ready(url: String, path: String) -> void:
	if url != _url or not _here():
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
	var track: Dictionary = _music.get("laeuft", {})
	if track.is_empty():
		return
	var station := str(_music.get("sender_name", ""))
	_note.text = "♪ %s – %s   (%s)" % [track.get("titel", ""), track.get("kuenstler", ""), station]
	_note_left = NOTE_SECONDS
	_note.modulate.a = 1.0
	_note.visible = true
