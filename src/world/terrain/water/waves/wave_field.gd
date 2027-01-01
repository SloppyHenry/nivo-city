class_name WaveField
extends Node
## Waves on the water near the camera: a height field on the GPU ([constant STEP_SHADER]) that
## two viewports compute in turn, one fixed step of [constant STEP] s at a time, whatever the
## frame rate. It follows the camera in whole texels ([WaveGrid]), dry ground, walls and water
## of another level are its edge (the mask from [WaterQuery]). The surface shaders read it
## through the globals wave_map, wave_area and wave_info (water_waves.gdshaderinc). Without
## water nearby or with nothing moving it rests and draws nothing.

const STEP_SHADER: Shader = preload("res://src/world/terrain/water/waves/wave_step.gdshader")
## Fixed step (s); at most [constant CATCH_UP] steps of delay are kept, older time is dropped.
const STEP := 1.0 / 30.0
const CATCH_UP := 3
## Full and simple level: texels, metres, mask texels.
const FULL := Vector3i(512, 32, 64)
const SIMPLE := Vector3i(256, 20, 32)
## After this long without a drop the field rests (s); the waves have died down by then.
const QUIET_S := 10.0
## How often the mask may be built anew at most (s) and how often to look for water at all.
const MASK_EVERY := 0.4
const LOOK_EVERY := 1.0
## The clock of the wind's waves starts anew after this long (s).
const CLOCK_TURN := 7200.0
## Loss per step (step shader `damping`).
const DAMPING := 0.985
## Smoothing of the velocity (biharmonic, removes the finest ripples; stable while
## 8 * c² + 128 * SMOOTH - 3 <= 1 / DAMPING) and breaking: from BREAK_FROM m height the loss
## grows softly, at BREAK_FULL m a step keeps only 1 - BREAK_LOSS.
## SMOOTH lies only about 0.7 % inside that limit (the step turns unstable from a Laplace
## eigenvalue of about 8.06, the grid has 8): change it only with the edge and circle tests.
const SMOOTH := 0.003
const BREAK_FROM := 0.8
const BREAK_FULL := 1.5
const BREAK_LOSS := 0.3

var grid := WaveGrid.new(FULL.x, FULL.y, FULL.z)
var sources := WaveSources.new()
## true while steps are computed.
var running := false
## Steps done since the start (tests).
var steps := 0
## What the water shaders got for this picture ([method WaveHull.holes]).
var holes: Array[Projection] = []
## Camera stand-in for tests; else the viewport's camera.
var focus_override: Variant = null
## Tests: Callable(points: PackedVector2Array) -> samples instead of [method WaterQuery.at_many].
var sample_fn := Callable()
## Measured CPU time of the last frame in µs (abnahme).
var cpu_us := 0
## The wind's waves take part in the field (off only to compare frame times).
var chop := true

var _views: Array[SubViewport] = []
var _mats: Array[ShaderMaterial] = []
var _mask := ImageTexture.new()
## Last mask picture (debug view).
var mask_img: Image = null
var _turn := 0
var _acc := 0.0
var _quiet := QUIET_S
var _mask_wait := 0.0
var _look_wait := 0.0
var _drift := Vector2.ZERO
var _open := true
var _modes: Node = null
var _modes_next := 0


func _ready() -> void:
	# After every body has moved: the holes lie where the boats are drawn in this picture.
	process_priority = 100
	_build(_full())
	Settings.changed.connect(_on_settings_changed)
	_publish(false)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"wave_info", Vector4.ZERO)
	var none := Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"wave_hulls", none)


static func _full() -> bool:
	return Settings.data.graphics.light_quality >= SettingsOptions.Quality.HIGH


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics" and (grid.size == FULL.x) != _full():
		_build(_full())


func _build(full: bool) -> void:
	for v: SubViewport in _views:
		v.queue_free()
	_views.clear()
	_mats.clear()
	var lv := FULL if full else SIMPLE
	grid = WaveGrid.new(lv.x, lv.y, lv.z)
	sources.full = full
	for i: int in 2:
		var v := SubViewport.new()
		v.size = Vector2i(lv.x, lv.x)
		v.use_hdr_2d = true
		v.disable_3d = true
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		v.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		var rect := ColorRect.new()
		rect.size = Vector2(lv.x, lv.x)
		var m := ShaderMaterial.new()
		m.shader = STEP_SHADER
		m.set_shader_parameter(&"texels", float(lv.x))
		m.set_shader_parameter(&"ripple_smooth", SMOOTH)
		m.set_shader_parameter(&"break_at", Vector3(BREAK_FROM, BREAK_FULL, BREAK_LOSS))
		m.set_shader_parameter(&"mask", _mask)
		rect.material = m
		v.add_child(rect)
		add_child(v)
		_views.append(v)
		_mats.append(m)
	_mats[0].set_shader_parameter(&"state", _views[1].get_texture())
	_mats[1].set_shader_parameter(&"state", _views[0].get_texture())
	grid.level = NAN
	_mask_wait = 0.0
	_look_wait = 0.0


func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	WaterChop.clock = fmod(WaterChop.clock + delta, CLOCK_TURN)
	_publish_holes()
	_tick(delta)
	cpu_us = Time.get_ticks_usec() - t0


func _tick(delta: float) -> void:
	var at: Variant = _focus()
	_publish_rain()
	if at == null:
		return
	var focus: Vector2 = at
	_look_wait -= delta
	_mask_wait -= delta
	if _mask_wait <= 0.0 and (grid.mask_stale(focus) or _look_wait <= 0.0):
		refresh_mask(focus)
	if is_nan(grid.level):
		_rest()
		return
	_acc = minf(_acc + delta, STEP * CATCH_UP)
	if _acc < STEP:
		return
	_acc -= STEP
	var drops := sources.gather(STEP, grid)
	_quiet = 0.0 if not drops.is_empty() or _breaks() else _quiet + STEP
	if _quiet >= QUIET_S:
		_rest()
		return
	step(focus, drops)


## Whether the wind's waves break at an edge or a hull here: full level, open water.
func _breaks() -> bool:
	return sources.full and chop and _open and (grid.edged or not sources.hulls.is_empty())


## One step now with [param drops] (x, z, radius m, strength) around [param focus].
func step(focus: Vector2, drops: Array[Vector4]) -> void:
	grid.follow(focus)
	var packed := grid.pack(drops)
	var m := _mats[_turn]
	m.set_shader_parameter(&"shift", Vector2(grid.shift))
	m.set_shader_parameter(&"drift", _drift * STEP / grid.texel())
	m.set_shader_parameter(&"mask_rect", grid.mask_rect())
	var arr := packed.duplicate()
	arr.resize(WaveGrid.MAX_DROPS)
	m.set_shader_parameter(&"drops", arr)
	m.set_shader_parameter(&"drop_count", packed.size())
	m.set_shader_parameter(&"hulls", grid.pack_hulls(sources.hulls))
	var area := Vector4(grid.origin.x, grid.origin.y, grid.meters, WaterChop.clock)
	m.set_shader_parameter(&"chop_area", area)
	m.set_shader_parameter(&"chop_wind", WaterChop.wind() if _breaks() else -1.0)
	m.set_shader_parameter(&"hull_count", mini(sources.hulls.size() / 2, WaveHull.MOST))
	_views[_turn].render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.global_shader_parameter_set(&"wave_map", _views[_turn].get_texture())
	_turn = 1 - _turn
	steps += 1
	if not running:
		running = true
	_publish(true)


func _rest() -> void:
	if running:
		running = false
		_publish(false)


## Builds the edge mask around [param focus] anew and picks the field's water level.
func refresh_mask(focus: Vector2) -> void:
	_mask_wait = MASK_EVERY
	_look_wait = LOOK_EVERY
	var was := grid.level
	var pts := grid.mask_points(focus)
	var samples: PackedFloat32Array = (
		sample_fn.call(pts) if sample_fn.is_valid() else WaterQuery.at_many(pts)
	)
	var here := NAN
	if not sample_fn.is_valid():
		var w := WaterQuery.at(focus)
		here = w.level if w.wet() else NAN
		_open = HousePools.at(focus) == null
	var bytes := grid.build_mask(samples, WaterQuery.STRIDE, focus, here)
	var img := Image.create_from_data(grid.mask_size, grid.mask_size, false, Image.FORMAT_L8, bytes)
	mask_img = img
	if _mask.get_width() == grid.mask_size:
		_mask.update(img)
	else:
		# A new texture underneath: hand it to the step shaders again.
		_mask.set_image(img)
		for m: ShaderMaterial in _mats:
			m.set_shader_parameter(&"mask", _mask)
	_drift = Vector2.ZERO
	if not is_nan(grid.level) and not sample_fn.is_valid():
		_drift = WaterQuery.at(focus).flow
	if is_nan(was) and not is_nan(grid.level):
		grid.place(focus)
		_quiet = 0.0


## The own figure or car while it is in or near the water, else the camera.
func _focus() -> Variant:
	if focus_override != null:
		return focus_override
	var own: Variant = _player_spot()
	if own != null and WaterQuery.at(own as Vector2).wet():
		return own
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return null
	return Vector2(cam.global_position.x, cam.global_position.z)


## Hands the hulls to the water shaders, every frame and not only with a step.
func _publish_holes() -> void:
	var focus: Variant = _focus()
	holes = WaveHull.holes(WaterQuery.bodies.entries(), focus if focus != null else Vector2.ZERO)
	RenderingServer.global_shader_parameter_set(&"wave_hulls", holes[0])
	RenderingServer.global_shader_parameter_set(&"wave_bows", holes[1])


func _publish(on: bool) -> void:
	RenderingServer.global_shader_parameter_set(
		&"wave_area",
		Vector4(
			grid.origin.x, grid.origin.y, grid.meters, 0.0 if is_nan(grid.level) else grid.level
		)
	)
	var info := Vector4(1.0 if on else 0.0, _rain(), grid.texel(), WaterChop.clock)
	RenderingServer.global_shader_parameter_set(&"wave_info", info)


func _publish_rain() -> void:
	if running:
		_publish(true)
	else:
		RenderingServer.global_shader_parameter_set(
			&"wave_info", Vector4(0.0, _rain(), grid.texel(), WaterChop.clock)
		)


func _player_spot() -> Variant:
	if _modes == null or not is_instance_valid(_modes):
		# Searching the tree is dear: at most once a second.
		var now := Time.get_ticks_msec()
		var vp := get_viewport()
		if vp == null or now < _modes_next:
			return null
		_modes_next = now + 1000
		_modes = vp.find_child("PlayerModeSwitch", true, false) as Node
		if _modes == null:
			return null
	return _modes.call(&"spot")


## Rain on the water 0..1: none while it snows.
static func _rain() -> float:
	return clampf(WeatherView.rain_now * (1.0 - WeatherView.snow_now * 2.0), 0.0, 1.0)


## Loss per step; 1.0 = none (lab measurements).
func set_damping(v: float) -> void:
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter(&"damping", v)


## The state texture last computed (tests read it back).
func current_texture() -> ViewportTexture:
	return _views[1 - _turn].get_texture()
