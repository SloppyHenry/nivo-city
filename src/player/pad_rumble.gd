class_name PadRumble
extends RefCounted
## Rumble on the pad in use, scaled by the setting `controls.vibration`.

## Speed loss in m/s within one physics step from which a car hit counts (braking loses
## far less), and the loss that gives full strength.
const CRASH_DROP := 2.5
const CRASH_FULL := 15.0


## Rumbles [param seconds] with the weak (high) and strong (low) motor.
static func pulse(weak: float, strong: float, seconds: float) -> void:
	var scale: float = Settings.data.controls.vibration
	var device := PadDevice.last_device
	if scale <= 0.0 or device < 0 or not InputHint.pad_active:
		return
	Input.start_joy_vibration(
		device, clampf(weak * scale, 0.0, 1.0), clampf(strong * scale, 0.0, 1.0), seconds
	)


## Strength 0..1 of a hit when the speed went from [param before] to [param after].
static func crash_strength(before: float, after: float) -> float:
	var drop := absf(before) - absf(after)
	if drop < CRASH_DROP:
		return 0.0
	return clampf(drop / CRASH_FULL, 0.25, 1.0)


## Short jolt for a car hit (speeds of one physics step).
static func car_step(before: float, after: float) -> void:
	var hit := crash_strength(before, after)
	if hit > 0.0:
		pulse(hit * 0.5, hit, 0.18 + 0.2 * hit)
