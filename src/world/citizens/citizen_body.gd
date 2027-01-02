class_name CitizenBody
extends Node3D
## The visible body of a person: a NivopixelV2 figure ([V2CitizenBody]) with walk animation.
##
## The facing is +z. Upper body, legs and arms remain as invisible joint nodes that
## gestures, getting up and knock-outs move; the V2 figure plays its own clips.

## Phase progress in radians per meter traveled.
const STRIDE_PER_METER: float = 2.6
## Max. Beinwinkel in rad.
const LEG_SWING: float = 0.7
## Arms swing opposite to the legs, with this fraction of the leg movement.
const ARM_SWING_FACTOR: float = 0.8
## Height of the upper body during the walk motion.
const BOB_HEIGHT: float = 0.03
## Return to the rest pose per second.
const EASE_SPEED: float = 10.0
## Full circle for the phase loop.
const TAU_FULL: float = TAU
## Head height above the torso for the total height.
const HEAD_HEIGHT: float = 0.4
## Greeting: duration (s, as in the simulation), wave speed (rad/s), head turn (rad).
const GREET_TIME: float = 1.6
const WAVE_RATE: float = 12.0
const HEAD_TURN: float = 0.7
## Stumbling: duration (s, as in the simulation) and lean of the whole body (rad).
const STUMBLE_TIME: float = 0.9
const STUMBLE_LEAN: float = 0.45
## Poses at a place (codes as the crowd sim sends them) and their shape.
const STAND := 1
const SIT := 2
const INSIDE := 3
const BEND := 4
const TALK := 5
const EAT := 6
## Standing aside looking at something (shop window, poster, phone in hand).
const LOOK := 7
const POSE_SPEED: float = 3.0
const BEND_LEAN: float = 0.5

## The profile the body was built from.
var profile: CitizenProfile
## Laufphase in rad, 0..TAU.
var phase: float = 0.0
## left hip joint (x = −LEG_OFFSET_X)
var leg_left: Node3D
## right hip joint (x = +LEG_OFFSET_X)
var leg_right: Node3D
## linkes Schultergelenk
var arm_left: Node3D
## rechtes Schultergelenk
var arm_right: Node3D
## Upper body joint, sits above the hips.
var upper: Node3D
## current stride strength 0..1
var _amount: float = 0.0
## Blend of the bent pose (0 to 1).
var _bend: float = 0.0
## The smooth 3D figure.
var _v2: V2CitizenBody = null


## Builds the body from the profile: upper body and two leg and two arm joints each.
func setup(p_profile: CitizenProfile) -> void:
	profile = p_profile
	upper = Node3D.new()
	upper.position.y = CitizenParts.LEG_HEIGHT
	add_child(upper)
	var pos: Vector3 = Vector3(-CitizenParts.LEG_OFFSET_X, CitizenParts.LEG_HEIGHT, 0.0)
	leg_left = _joint(pos)
	pos = Vector3(CitizenParts.LEG_OFFSET_X, CitizenParts.LEG_HEIGHT, 0.0)
	leg_right = _joint(pos)
	var arm_y: float = CitizenParts.LEG_HEIGHT + CitizenParts.TORSO_HEIGHT
	var arm_pos: Vector3 = Vector3(-CitizenParts.ARM_OFFSET_X, arm_y, 0.0)
	arm_left = _joint(arm_pos)
	arm_pos = Vector3(CitizenParts.ARM_OFFSET_X, arm_y, 0.0)
	arm_right = _joint(arm_pos)
	scale = Vector3(
		profile.height_scale * profile.build, profile.height_scale, profile.height_scale
	)
	_v2 = V2CitizenBody.new()
	_v2.name = "V2Body"
	add_child(_v2)
	_v2.setup(profile)


## Invisible joint node at [param pos].
func _joint(pos: Vector3) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = pos
	add_child(joint)
	return joint


## Angle of the leg or arm axis at phase p.
static func swing_angle(p: float) -> float:
	return sin(p)


## Progress animation: moved is the distance traveled this frame in
## meters; walking controls the stride strength.
func animate(delta: float, moved: float, walking: bool) -> void:
	if walking:
		phase = fmod(phase + moved * STRIDE_PER_METER, TAU_FULL)
		_amount = move_toward(_amount, 1.0, EASE_SPEED * delta)
	else:
		_amount = move_toward(_amount, 0.0, EASE_SPEED * delta)
	var s: float = swing_angle(phase) * LEG_SWING * _amount
	leg_left.rotation.x = s
	leg_right.rotation.x = -s
	arm_left.rotation.x = -s * ARM_SWING_FACTOR
	arm_right.rotation.x = s * ARM_SWING_FACTOR
	var bob: float = absf(sin(phase)) * BOB_HEIGHT * _amount
	upper.position.y = CitizenParts.LEG_HEIGHT + bob
	if _v2 != null:
		_v2.animate(delta, moved, walking)


## Greeting and stumbling on top of the walk ([method animate] first). [param greet] and
## [param stumble] are the seconds left; the angles are relative to the facing (rad).
func gesture(delta: float, greet: float, greet_turn: float, stumble: float, push: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	if greet > 0.0:
		var up := clampf(greet / 0.3, 0.0, 1.0) * clampf((GREET_TIME - greet) / 0.3, 0.0, 1.0)
		arm_right.rotation.x = lerpf(arm_right.rotation.x, -2.6, up)
		arm_right.rotation.z = up * (0.35 + sin(t * WAVE_RATE) * 0.3)
	else:
		arm_right.rotation.z = move_toward(arm_right.rotation.z, 0.0, EASE_SPEED * delta)
	var turn := clampf(wrapf(greet_turn, -PI, PI), -HEAD_TURN, HEAD_TURN) if greet > 0.0 else 0.0
	upper.rotation.y = move_toward(upper.rotation.y, turn, EASE_SPEED * 0.4 * delta)
	var lean := Vector2.ZERO
	if stumble > 0.0:
		var k := sin(clampf(stumble / STUMBLE_TIME, 0.0, 1.0) * PI) * STUMBLE_LEAN
		lean = Vector2(cos(push), sin(push)) * k
		arm_left.rotation.z = -k * 2.5 + sin(t * 17.0) * k
		arm_right.rotation.z = k * 2.5 - sin(t * 15.0) * k
	elif greet <= 0.0:
		arm_left.rotation.z = move_toward(arm_left.rotation.z, 0.0, EASE_SPEED * delta)
	rotation.x = move_toward(rotation.x, lean.x, EASE_SPEED * delta)
	rotation.z = move_toward(rotation.z, -lean.y, EASE_SPEED * delta)


## Pose at a place on top of walk and gestures: seated (lowered, legs forward) or bent
## down; [param pose] like [constant CitizenBody.SIT].
func pose_at(delta: float, pose: int) -> void:
	if _v2 != null:
		_v2.pose_at(pose)
	_bend = move_toward(_bend, 1.0 if pose == BEND else 0.0, POSE_SPEED * delta)
	upper.rotation.x = BEND_LEAN * _bend
	var t := Time.get_ticks_msec() * 0.001 + float(get_instance_id() % 97)
	if pose == TALK:
		# Hands move while talking, the head nods a little.
		arm_right.rotation.x = -0.5 + sin(t * 3.1) * 0.35
		arm_left.rotation.x = -0.2 + sin(t * 2.3 + 1.0) * 0.2
		upper.rotation.x = sin(t * 1.7) * 0.05
	elif pose == EAT:
		# Food in the left hand, the right goes to the mouth every few seconds.
		arm_left.rotation.x = -0.9
		var bite := clampf(sin(t * 1.3) * 2.0 - 1.0, 0.0, 1.0)
		arm_right.rotation.x = lerpf(-0.6, -2.3, bite)
	elif pose == LOOK:
		# Phone (or a hand at the chin) in front, slightly bent forward.
		arm_right.rotation.x = -1.3
		upper.rotation.x = 0.12
	# The V2 SitDown clip lowers the body itself; dropping here as well sinks it.
	position.y = 0.0


## Reaction to something in the street ([CitizenReact]) with the head turn [param turn]
## (rad, relative to the body).
func react(code: int, turn: float) -> void:
	if _v2 != null:
		_v2.react(code, turn)
	CitizenFright.show_on(self, code)
	CigaretteProp.show_on(_v2, code == CitizenReact.SMOKE)


## Clip in the water ([SwimClips]) at playback speed [param pace]; empty = on land again.
func swim(clip: StringName, pace: float) -> void:
	if _v2 != null:
		_v2.swim(clip, pace)


## Falling into the water [param owner] loses umbrella, hat and phone ([Flotsam]).
func let_go(owner: Node3D) -> void:
	if _v2 != null:
		_v2.let_go(owner)


## Expression on the monitor head ([method V2CitizenBody.show_face]).
func show_face(cell: String, blink: bool = true) -> void:
	if _v2 != null:
		_v2.show_face(cell, blink)


## Total height of the person in meters, from sole to crown.
func total_height() -> float:
	return (
		(CitizenParts.LEG_HEIGHT + CitizenParts.TORSO_HEIGHT + HEAD_HEIGHT) * profile.height_scale
	)
