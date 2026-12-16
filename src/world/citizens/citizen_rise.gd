class_name CitizenRise
extends RefCounted
## Display of getting up after a knock-out and of the unsteady first steps. The simulation
## picks the way and the progress ([code]Hit::rise[/code]); here only key poses are blended:
## sit up and over the knees, push up from a wall, or sit dazed with a hand at the head.
## Runs after [method CitizenBody.pose_at] and [method CitizenKo.show_on] and overrides them.

const KNEES := 1
const WALL := 2
const DAZED := 3
## Height of the hips when sitting (m, below standing) and when kneeling.
const SIT_DROP := -CitizenParts.LEG_HEIGHT * 0.45
const KNEEL_DROP := -CitizenParts.LEG_HEIGHT * 0.35
## Key poses: progress, tilt (1 flat on the back, negative leaning forward), drop of the hips,
## legs, left arm, right arm, upper body forward (rad; arms negative = forward and up).
const KEYS := {
	KNEES:
	[
		[0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.3, 0.05, SIT_DROP, -1.4, 0.6, 0.6, 0.2],
		[0.62, -0.25, KNEEL_DROP, 1.3, -0.8, -0.3, 0.3],
		[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	WALL:
	[
		[0.0, 0.14, SIT_DROP, -1.4, 0.0, 0.0, 0.0],
		[0.35, 0.08, SIT_DROP, -0.7, 0.9, 0.9, 0.25],
		[0.7, 0.0, SIT_DROP * 0.45, -0.3, 0.6, 0.5, 0.35],
		[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
	DAZED:
	[
		[0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0],
		[0.2, 0.05, SIT_DROP, -1.4, 0.5, 0.5, 0.25],
		[0.35, 0.0, SIT_DROP, -1.4, 0.5, -2.5, 0.35],
		[0.62, 0.0, SIT_DROP, -1.2, 0.5, -2.5, 0.3],
		[0.8, -0.15, KNEEL_DROP * 0.6, -0.4, -0.4, -0.6, 0.35],
		[1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	],
}
## Sway of the dazed steps (rad) and its rate (1/s).
const SWAY := 0.14
const SWAY_RATE := 3.2


## Applies way [param kind] at progress [param k] and the [param daze] of the first steps.
static func show_on(body: CitizenBody, kind: int, k: float, daze: float) -> void:
	if KEYS.has(kind):
		_pose(body, KEYS[kind], k, kind)
	elif daze > 0.0:
		var t := Time.get_ticks_msec() * 0.001 + float(body.get_instance_id() % 53)
		body.rotation.z = sin(t * SWAY_RATE) * SWAY * daze
		body.rotation.x = sin(t * SWAY_RATE * 0.7) * SWAY * 0.5 * daze


static func _pose(body: CitizenBody, keys: Array, k: float, kind: int) -> void:
	var p := sample(keys, k)
	body.rotation.x = -PI * 0.5 * p[1]
	body.rotation.z = 0.0
	var smooth := body.get_node_or_null("V2Body") as Node3D
	if smooth != null and smooth.visible:
		# The rigged body has its own sit clip; only the whole body tips.
		body.position.y = CitizenKo.LYING_Y * maxf(p[1], 0.0)
		return
	body.position.y = p[2] + CitizenKo.LYING_Y * maxf(p[1], 0.0)
	body.leg_left.rotation.x = p[3]
	body.leg_right.rotation.x = p[3]
	body.arm_left.rotation.x = p[4]
	body.arm_right.rotation.x = p[5]
	body.upper.rotation.x = p[6]
	if kind == DAZED and k > 0.35 and k < 0.62:
		# Shaking the head clear.
		body.upper.rotation.y = sin(Time.get_ticks_msec() * 0.009) * 0.25


## Key pose at progress [param k], smoothly blended between the neighbouring keys.
static func sample(keys: Array, k: float) -> PackedFloat32Array:
	var out := PackedFloat32Array(keys[keys.size() - 1])
	for i: int in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if k > b[0]:
			continue
		var u := clampf((k - a[0]) / maxf(b[0] - a[0], 1e-4), 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		for j: int in a.size():
			out[j] = lerpf(a[j], b[j], u)
		return out
	return out
