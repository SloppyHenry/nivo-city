class_name CinemaFilm
extends Node3D
## Shows the film of the hall ([member ClientState.cinema]) on its screen and lets it sound from
## there. The browser program only runs while a film is on in the hall the player sits in; if it
## is missing or fails, the still picture stays and the game goes on.

## What the player program learned: {aktion: gemeldet|fehler, …} for the server.
signal learned(wish: Dictionary)

const REACH := 70.0
const UNIT_SIZE := 14.0
const MIX_RATE := 48000.0
const BUFFER_SECONDS := 0.12

## Half the way to the server and back (s): the film is that much further than reported.
var delay: float = 0.0
var canvas := CinemaCanvas.new()
var _screen: RefCounted
var _sound := AudioStreamPlayer3D.new()
var _state: Dictionary = {}
var _reported: String = ""
var _failed: bool = false


func _ready() -> void:
	add_child(canvas)
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = BUFFER_SECONDS
	_sound.stream = stream
	_sound.bus = &"Music"
	_sound.top_level = true
	_sound.max_distance = REACH
	_sound.unit_size = UNIT_SIZE
	add_child(_sound)


func _exit_tree() -> void:
	stop()


## The player sits down in [param hall].
func open(hall: CinemaPlaces.Hall) -> void:
	stop()
	_failed = false
	canvas.hang(hall)
	_sound.position = hall.transform * hall.center


## Takes over the state of the hall; {} or no film = the still picture.
func show_state(state: Dictionary) -> void:
	_state = state
	var film: Dictionary = state.get("film", {})
	if film.is_empty():
		stop()
		return
	if _screen == null and not _start():
		return
	var age := (Time.get_ticks_msec() - int(state["empfangen_ms"])) / 1000.0
	_screen.call(
		&"show",
		str(film["video"]),
		float(state["position_ms"]) / 1000.0 + delay,
		Time.get_unix_time_from_system() - age,
		bool(state["laeuft"])
	)


func stop() -> void:
	canvas.show_film(null)
	_sound.stop()
	_reported = ""
	if _screen != null:
		_screen.call(&"stop")
		_screen = null


func is_running() -> bool:
	return _screen != null


func _process(_delta: float) -> void:
	if _screen == null:
		return
	_screen.call(&"update")
	if _screen == null:
		return
	canvas.show_film(_screen.call(&"get_texture"))
	_screen.call(&"fill_sound", _sound.get_stream_playback())
	_report()


func _start() -> bool:
	var program := CinemaBrowser.path()
	if _failed or program.is_empty():
		return false
	_screen = ClassDB.instantiate(CinemaBrowser.SCREEN)
	_screen.connect(&"failed", _on_failed)
	_screen.connect(&"refused", _on_refused)
	if not _screen.call(&"start", program):
		_on_failed()
		return false
	_sound.play()
	return true


## Title and length are only known here: the server goes on with the list by them.
func _report() -> void:
	var film: Dictionary = _state.get("film", {})
	var length: float = _screen.call(&"get_duration")
	var video := str(film.get("video", ""))
	if length <= 0.0 or video == _reported or is_nan(_screen.call(&"get_gap")):
		return
	_reported = video
	learned.emit(
		{
			"aktion": "gemeldet",
			"video": video,
			"titel": _screen.call(&"get_title"),
			"dauer_ms": int(length * 1000.0)
		}
	)


func _on_failed() -> void:
	_failed = true
	stop.call_deferred()


func _on_refused(video: String, code: int) -> void:
	canvas.show_film.call_deferred(null)
	learned.emit({"aktion": "fehler", "video": video, "code": code})
