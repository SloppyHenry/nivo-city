class_name BroadwayClips
extends Node
## Plays the clips on the Broadway screens: the sheets (about 40 MB) are loaded in the background
## when the camera comes near and dropped when it leaves; further away the stills remain.
## The option against flashing light keeps the stills and stops the tickers.

## Distance to the nearest screen house at which the clips come and go (m).
const NEAR := 220.0
const GONE := 320.0
const CHECK_S := 0.5

var _screens: Array[ShaderMaterial] = []
## Ticker material -> its pace.
var _tickers := {}
var _spots := PackedVector2Array()
var _wait := 0.0
var _wanted := false
var _loading := false
var _playing := false


## Takes over the [param materials] of a house at [param at].
func add(materials: Array[ShaderMaterial], at: Vector3) -> void:
	if materials.is_empty():
		return
	_spots.append(Vector2(at.x, at.z))
	for m: ShaderMaterial in materials:
		if m.shader == BroadwayScreens.SCREEN_SHADER:
			_screens.append(m)
		else:
			_tickers[m] = m.get_shader_parameter(&"speed")


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	_on_settings_changed(&"display")


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = CHECK_S
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		update(camera.global_position)


## Asks for the clips or drops them for a viewer at [param eye].
func update(eye: Vector3) -> void:
	var limit := GONE if _wanted else NEAR
	_wanted = not _calm() and _distance(Vector2(eye.x, eye.z)) < limit
	if _playing and not _wanted:
		_show({})
	elif _wanted and not _playing and not _loading:
		_loading = true
		for path: String in paths():
			ResourceLoader.load_threaded_request(path)
	if _loading:
		_finish_loading()


func is_playing() -> bool:
	return _playing


## All sheets, two per channel.
static func paths() -> PackedStringArray:
	var out := PackedStringArray()
	for channel: String in BroadwayScreens.CHANNELS:
		for n: int in [1, 2]:
			out.append(BroadwayScreens.DIR + "clip_%s_%d.png" % [channel, n])
	return out


## Collects the sheets as soon as all are there, even if nobody wants them any more.
func _finish_loading() -> void:
	for path: String in paths():
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var sheets := {}
	for path: String in paths():
		sheets[path] = ResourceLoader.load_threaded_get(path)
	_loading = false
	if _wanted:
		_show(sheets)


## Puts the [param sheets] (path -> texture) on the screens; empty = back to the stills.
func _show(sheets: Dictionary) -> void:
	_playing = not sheets.is_empty()
	var all := paths()
	for m: ShaderMaterial in _screens:
		var first: int = m.get_shader_parameter(&"first_spot")
		m.set_shader_parameter(&"clip_a", sheets.get(all[first]))
		m.set_shader_parameter(&"clip_b", sheets.get(all[first + 1]))
		m.set_shader_parameter(&"playing", _playing)


func _distance(eye: Vector2) -> float:
	var nearest := INF
	for spot: Vector2 in _spots:
		nearest = minf(nearest, eye.distance_to(spot))
	return nearest


func _calm() -> bool:
	return Settings.data.display.reduce_flashing


func _on_settings_changed(section: StringName) -> void:
	if section != &"display":
		return
	for m: ShaderMaterial in _tickers:
		m.set_shader_parameter(&"speed", 0.0 if _calm() else _tickers[m])
