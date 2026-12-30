class_name BuskerMusic
extends AudioStreamPlayer3D
## What a busker plays: calm guitar pieces in random order, with a short rest in between.
## The next piece loads in the background during the rest.

const HEAR_M := 28.0
const LEVEL_DB := -5.0
## Rest between two pieces (s), shortest and longest.
const REST_S := Vector2(10.0, 20.0)

var _piece := ""
var _rest := 0.0


func _ready() -> void:
	volume_db = LEVEL_DB
	max_distance = HEAR_M
	bus = &"SFX"
	finished.connect(_on_finished)
	_prepare(0.0)


func _exit_tree() -> void:
	if is_processing():
		ResourceLoader.load_threaded_get(_piece)  # a request has to be collected
		set_process(false)


func _process(delta: float) -> void:
	_rest -= delta
	if _rest > 0.0:
		return
	if ResourceLoader.load_threaded_get_status(_piece) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	stream = ResourceLoader.load_threaded_get(_piece) as AudioStream
	play()


## Any piece but [param last].
static func other_than(last: String) -> String:
	var pieces := SoundPaths.BUSKER.filter(func(path: String) -> bool: return path != last)
	return pieces.pick_random()


func _on_finished() -> void:
	_prepare(randf_range(REST_S.x, REST_S.y))


func _prepare(rest: float) -> void:
	_piece = other_than(_piece)
	_rest = rest
	ResourceLoader.load_threaded_request(_piece)
	set_process(true)
