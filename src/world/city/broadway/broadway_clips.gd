class_name BroadwayClips
extends Node
## Plays the clips on the screens of the city: the two sheets of a channel (about 5 MB) are loaded
## in the background when the camera comes near one of its screens and dropped when it leaves;
## further away the stills remain. A big screen plays from further off than a small one.
## The option against flashing light keeps the stills and stops
## the tickers.

## Distance to a small screen at which its clips come and go (m); bigger ones reach further.
const NEAR := 160.0
const GONE := 230.0
## Reach per metre of the longer side of a screen: about 18 pixels high at 720 lines.
const PER_M := 27.0
## No screen plays from further off (m).
const FARTHEST := 600.0
const CHECK_S := 0.5
## Meta on a ticker material: its pace, also while it stands still.
const PACE := &"pace"


## A channel of [constant BroadwayScreens.CHANNELS] in this city.
class Channel:
	var screens: Array[ShaderMaterial] = []
	## Places of its screens as x, z and reach; of stacks of video boards by stack.
	var spots := PackedVector3Array()
	var stacks: Dictionary[String, Vector3] = {}
	var paths := PackedStringArray()
	var wanted := false
	var loading := false
	var playing := false


## First spot -> channel.
var _channels: Dictionary[int, Channel] = {}
var _tickers: Array[ShaderMaterial] = []
var _wait := 0.0


## Takes over the [param materials] of a house at [param at].
func add(materials: Array[ShaderMaterial], at: Vector3) -> void:
	for m: ShaderMaterial in materials:
		var c := _take_over(m)
		if c != null:
			c.spots.append(_spot(m, at))


## The stack [param batch] of video boards with [param materials] stands around [param at].
func put(batch: String, materials: Array[ShaderMaterial], at: Vector3) -> void:
	for m: ShaderMaterial in materials:
		var c := _take_over(m)
		if c != null:
			c.stacks[batch] = _spot(m, at)


## The stack [param batch] is gone or about to be built anew.
func take(batch: String) -> void:
	for c: Channel in _channels.values():
		c.stacks.erase(batch)


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	_on_settings_changed(&"display")


func _exit_tree() -> void:
	for c: Channel in _channels.values():
		_show(c, null, null)  # the material of a video board outlives the city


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
	for c: Channel in _channels.values():
		c.wanted = not _calm() and _in_reach(c, Vector2(eye.x, eye.z))
		if c.playing and not c.wanted:
			_show(c, null, null)
		elif c.wanted and not c.playing and not c.loading:
			c.loading = true
			for path: String in c.paths:
				ResourceLoader.load_threaded_request(path)
		if c.loading:
			_finish_loading(c)


## Whether any clip plays.
func is_playing() -> bool:
	return _channels.values().any(func(c: Channel) -> bool: return c.playing)


## Distance at which a screen with a longer side of [param size_m] starts to play (m).
static func reach_of(size_m: float) -> float:
	return clampf(size_m * PER_M, NEAR, FARTHEST)


## All sheets, two per channel.
static func paths() -> PackedStringArray:
	var out := PackedStringArray()
	for channel: String in BroadwayScreens.CHANNELS:
		for n: int in [1, 2]:
			out.append(BroadwayScreens.DIR + "clip_%s_%d.png" % [channel, n])
	return out


## Collects both sheets as soon as they are there, even if nobody wants them any more.
func _finish_loading(c: Channel) -> void:
	for path: String in c.paths:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var first := ResourceLoader.load_threaded_get(c.paths[0]) as Texture2D
	var second := ResourceLoader.load_threaded_get(c.paths[1]) as Texture2D
	c.loading = false
	if c.wanted:
		_show(c, first, second)


## Puts the sheets on the screens of [param c]; null = back to the stills.
func _show(c: Channel, first: Texture2D, second: Texture2D) -> void:
	c.playing = first != null and second != null
	for m: ShaderMaterial in c.screens:
		m.set_shader_parameter(&"clip_a", first)
		m.set_shader_parameter(&"clip_b", second)
		m.set_shader_parameter(&"playing", c.playing)


## The channel of screen [param m], which plays along from now on; null for a ticker.
func _take_over(m: ShaderMaterial) -> Channel:
	if m.shader != BroadwayScreens.SCREEN_SHADER:
		if not _tickers.has(m):
			_tickers.append(m)
			m.set_meta(PACE, m.get_meta(PACE, m.get_shader_parameter(&"speed")))
			_pace(m)
		return null
	var first: int = m.get_shader_parameter(&"first_spot")
	if not _channels.has(first):
		_channels[first] = Channel.new()
		_channels[first].paths = paths().slice(first, first + 2)
	var c := _channels[first]
	if not c.screens.has(m):
		var other: ShaderMaterial = null if c.screens.is_empty() else c.screens[0]
		for part: StringName in [&"clip_a", &"clip_b", &"playing"]:
			var now: Variant = other.get_shader_parameter(part) if other != null else null
			m.set_shader_parameter(part, now if now != null or part != &"playing" else false)
		c.screens.append(m)
	return c


## Whether one of the screens of [param c] is near enough; a playing one stays a little longer.
func _in_reach(c: Channel, eye: Vector2) -> bool:
	var stretch := GONE / NEAR if c.wanted else 1.0
	var near := func(spot: Vector3) -> bool:
		return eye.distance_to(Vector2(spot.x, spot.y)) < spot.z * stretch
	return Array(c.spots).any(near) or c.stacks.values().any(near)


func _spot(m: ShaderMaterial, at: Vector3) -> Vector3:
	return Vector3(at.x, at.z, reach_of(m.get_meta(BroadwayScreens.SIZE, 0.0)))


func _calm() -> bool:
	return Settings.data.display.reduce_flashing


func _pace(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"speed", 0.0 if _calm() else m.get_meta(PACE))


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		for m: ShaderMaterial in _tickers:
			_pace(m)
