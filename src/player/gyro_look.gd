class_name GyroLook
extends RefCounted
## Looking around on foot by tilting the pad (motion sensors read by Godot, e.g. DualSense,
## Switch Pro or the Steam Deck with Steam Input off). With Steam Input on, Steam's
## "gyro to mouse" arrives as mouse movement instead.
## The sensors calibrate themselves only while a menu is open, never while aiming.

## Rotation rate below which the pad counts as still (rad/s), against drift.
const DEADZONE := 0.03

static var _device := -1


## Camera turn for this frame (rad, x right, y down like the mouse); zero without gyro.
static func read(delta: float) -> Vector2:
	var controls: ControlsSettings = Settings.data.controls
	if not controls.gyro or not PadMode.active() or not PadDevice.has_gyro():
		return Vector2.ZERO
	var device := PadDevice.last_device
	if _device != device:
		_device = device
		Input.set_joy_motion_sensors_enabled(device, true)
	if Input.is_joy_motion_sensors_auto_calibration_enabled(device):
		Input.set_joy_motion_sensors_auto_calibration_enabled(device, false)
	return amount(Input.get_joy_gyroscope(device), delta, controls.gyro_sensitivity)


## A menu is open: let the sensors calibrate while the player rests.
static func rest() -> void:
	if _device >= 0 and not Input.is_joy_motion_sensors_auto_calibration_enabled(_device):
		Input.set_joy_motion_sensors_auto_calibration_enabled(_device, true)


## Pure mapping (testable): yaw (y, counter-clockwise positive) turns left, pitch (x) up.
static func amount(rate: Vector3, delta: float, sensitivity: float) -> Vector2:
	var yaw := rate.y if absf(rate.y) > DEADZONE else 0.0
	var pitch := rate.x if absf(rate.x) > DEADZONE else 0.0
	return Vector2(-yaw, -pitch) * delta * sensitivity
