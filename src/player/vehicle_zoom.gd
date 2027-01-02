class_name VehicleZoom
extends RefCounted
## Distance of the camera behind cars, buses and boats: mouse wheel, trackpad and the pad change
## it. The choice is kept in the settings, one for cars and one for large vehicles.

const MIN := ControlsSettings.MIN_CAR_ZOOM
const MAX := ControlsSettings.MAX_CAR_ZOOM
## Share per wheel notch.
const STEP := 0.1
## What the button of the pad steps through.
const PAD_STEPS: Array[float] = [0.75, 1.0, 1.5, 2.0]
const PAD_ACTION := &"car_zoom"
## The settings are written this long (s) after the last change.
const SAVE_AFTER := 1.0

static var _changes := 0


## Factor on the usual distance; [param big] = bus, truck, van.
static func of(big: bool) -> float:
	var controls: ControlsSettings = Settings.data.controls
	return controls.big_zoom if big else controls.car_zoom


## Takes [param event] if it zooms; true if it did.
static func take(event: InputEvent, big: bool, tree: SceneTree) -> bool:
	var now := of(big)
	var next := clampf(now * (1.0 + STEP * steps(event)), MIN, MAX)
	if is_equal_approx(next, now):
		return false
	_keep(next, big, tree)
	return true


## The button of the pad steps through the distances; asked every physics step.
static func poll_pad(big: bool, tree: SceneTree) -> void:
	if Input.is_action_just_pressed(PAD_ACTION):
		_keep(next_step(of(big)), big, tree)


static func _keep(next: float, big: bool, tree: SceneTree) -> void:
	var controls: ControlsSettings = Settings.data.controls
	controls.set(&"big_zoom" if big else &"car_zoom", next)
	_save_later(tree)


## Notches of [param event]: wheel, two fingers on the trackpad, pinch; positive = further away.
static func steps(event: InputEvent) -> float:
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		match wheel.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				return -1.0
			MOUSE_BUTTON_WHEEL_DOWN:
				return 1.0
	var pinch := event as InputEventMagnifyGesture
	if pinch != null and pinch.factor > 0.01:
		return (1.0 - pinch.factor) * 8.0
	var swipe := event as InputEventPanGesture
	if swipe != null and absf(swipe.delta.y) > 0.01:
		return swipe.delta.y * 0.6
	return 0.0


## The next distance of the pad after [param now]; after the furthest the closest.
static func next_step(now: float) -> float:
	for z: float in PAD_STEPS:
		if z > now + 0.01:
			return z
	return PAD_STEPS[0]


static func _save_later(tree: SceneTree) -> void:
	_changes += 1
	if tree == null:
		return
	var mine := _changes
	tree.create_timer(SAVE_AFTER).timeout.connect(
		func() -> void:
			if mine == _changes:
				Settings.save()
	)
