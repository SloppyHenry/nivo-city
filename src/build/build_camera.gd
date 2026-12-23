class_name BuildCamera
extends EditorCamera
## Build camera: [EditorCamera] (WASD, mouse wheel up to [member max_height], Q/E rotate,
## middle mouse button) plus right-drag to pan and smooth travel to a point.
## Input comes from [BuildMode] through [method handle_input]; its own
## `_unhandled_input` handling is off so events don't count twice.

## Height changed by mouse wheel etc.: the camera height has changed.
signal height_changed(height: float)

## How quickly the travel to the target decays (per second).
const FLY_RATE := 7.0

var active := false
var _fly_to: Variant = null
var _last_height := -1.0


func _ready() -> void:
	super()
	near = 1.0
	set_process_unhandled_input(false)
	UnderwaterHaze.attach(self)


func _process(delta: float) -> void:
	if not active:
		return
	if _fly_to != null:
		var goal: Vector2 = _fly_to
		target = target.lerp(goal, 1.0 - exp(-FLY_RATE * delta))
		if target.distance_to(goal) < 0.5:
			target = goal
			_fly_to = null
		_apply()
	super(delta)
	if not is_equal_approx(height, _last_height):
		_last_height = height
		height_changed.emit(height)


## Travels smoothly to world point [p] (xz).
func fly_to(p: Vector2) -> void:
	_fly_to = p
	_anchor = null


## True while travelling after [method fly_to].
func is_flying() -> bool:
	return _fly_to != null


## Fits zoom range and panning area to [param map]: up to about half its longer side.
func fit_map(map: MapData) -> void:
	bounds = map.bounds
	max_height = clampf(maxf(map.size.x, map.size.y) * 0.5, 600.0, 1500.0)


## Jumps to point [p] (xz) at height [h] immediately.
func jump_to(p: Vector2, h: float) -> void:
	_fly_to = null
	_anchor = null
	target = p
	height = clampf(h, MIN_HEIGHT, max_height)
	_vis_height = height
	snap_ground()
	_apply()


## Public movement API for the gamepad path.
func pan_by(delta: Vector2) -> void:
	target += delta
	_fly_to = null
	_anchor = null
	_apply()


## Change height (LT/RT).
func zoom_by(delta: float) -> void:
	height = clampf(height + delta, MIN_HEIGHT, max_height)
	_apply()


## Change view angle (D-pad).
func turn_by(delta: float) -> void:
	turn(delta)


## Right-drag pans, otherwise like [EditorCamera].
func handle_input(event: InputEvent) -> void:
	if not active:
		return
	var mm := event as InputEventMouseMotion
	if mm != null and mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		target -= view_dir(mm.relative) * (height / 400.0)
		_fly_to = null
		_anchor = null
		_apply()
		return
	super(event)
