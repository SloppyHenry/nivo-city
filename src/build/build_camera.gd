class_name BuildCamera
extends EditorCamera
## Bau-Kamera: [EditorCamera] (WASD, Mausrad 25–900 m, Q/E drehen, mittlere Maustaste)
## plus Rechtsziehen zum Verschieben und weiches Fahren zu einem Punkt.
## Die Eingabe kommt vom [BuildMode] über [method handle_input]; eigene
## `_unhandled_input`-Auswertung ist aus, damit Ereignisse nicht doppelt zählen.

## Höhenänderung durch Mausrad usw.: Kamerahöhe hat sich geändert.
signal height_changed(height: float)

## Wie schnell die Fahrt zum Ziel abklingt (je Sekunde).
const FLY_RATE := 7.0

var active := false
var _fly_to: Variant = null
var _last_height := -1.0


func _ready() -> void:
	super()
	near = 1.0
	set_process_unhandled_input(false)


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


## Fährt weich zum Weltpunkt [p] (xz).
func fly_to(p: Vector2) -> void:
	_fly_to = p


## Sofort an den Punkt [p] (xz) mit Höhe [h].
func jump_to(p: Vector2, h: float) -> void:
	_fly_to = null
	target = p
	height = clampf(h, MIN_HEIGHT, MAX_HEIGHT)
	_apply()


## Öffentliche Bewegungs-API für den Gamepad-Pfad (B6-D).
func pan_by(delta: Vector2) -> void:
	target += delta
	_fly_to = null
	_apply()


## Höhe ändern (LT/RT).
func zoom_by(delta: float) -> void:
	height = clampf(height + delta, MIN_HEIGHT, MAX_HEIGHT)
	_apply()


## Blickwinkel ändern (D-Pad).
func turn_by(delta: float) -> void:
	yaw += delta
	_apply()


## Rechtsziehen verschiebt, sonst wie [EditorCamera].
func handle_input(event: InputEvent) -> void:
	if not active:
		return
	var mm := event as InputEventMouseMotion
	if mm != null and mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		target -= mm.relative.rotated(-deg_to_rad(yaw)) * (height / 400.0)
		_fly_to = null
		_apply()
		return
	super(event)
