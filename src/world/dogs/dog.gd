class_name Dog
extends Node3D
## The little dog on the leash: body with leg pairs and a glowing
## leash to the person's hand.
##
## The dog lives in world coordinates (`top_level = true` in [method setup]),
## so it doesn't follow the person's rotation.

## Turn speed of the dog in rad/s.
const TURN_SPEED: float = 8.0
## Leash thickness in meters.
const LEASH_THICKNESS: float = 0.03
## Leash glow as emission energy.
const LEASH_ENERGY: float = 2.0
## Offset above the body for the leash attachment; stays at 0.
const HEAD_OFFSET: float = 0.2
## Below this distance the dog counts as standing.
const MOVING_MIN: float = 0.0001
## Speed at which the legs return to the rest pose, per second.
const REST_SPEED: float = 6.0
## Minimum length for the leash to be aligned.
const ALIGN_MIN: float = 0.001
## Actions from the crowd sim (Rust): walking, sniffing another dog, marking a post,
## off the leash.
enum Act { WALK, SNIFF, MARK, LOOSE }
## A guest's runaway dog glides to the last known place this fast (m/s).
const LOOSE_SPEED: float = 6.5
## Nose dip while sniffing, in rad, and the wiggle of the sniffing body.
const SNIFF_DIP: float = 0.35
const SNIFF_WAG: float = 0.12
const WAG_SPEED: float = 14.0
## Body roll and lifted back legs while marking, in rad.
const MARK_ROLL: float = 0.12
const MARK_LEG: float = 0.9
## Head bob while barking, in rad, and its speed.
const BARK_BOB: float = 0.25
const BARK_SPEED: float = 30.0
## How quickly a pose blends in and out, per second.
const POSE_SPEED: float = 5.0
## Bark volume in dB and audible range in meters.
const BARK_DB: float = -11.0
const BARK_RANGE: float = 30.0
## Dog sizes below these limits bark with the small / medium recording.
const BARK_SIZE_LIMITS := Vector2(0.77, 0.94)
## Pitch for the smallest and largest dog, so dogs of one class still differ.
const BARK_PITCH := Vector2(1.12, 0.9)

## Profile of the person walking the dog.
var _feet := FootSnap.new()
var profile: CitizenProfile
## Body with head, ears, tail and collar.
var body: MeshInstance3D
## Front leg joint (+z) with one leg pair.
var front_legs: Node3D
## Rear leg joint (−z) with one leg pair.
var back_legs: Node3D
## The glowing leash between hand and collar.
var leash: MeshInstance3D
## Dog position in the xz plane.
var pos: Vector2 = Vector2.ZERO
## Walk phase in rad for the leg animation.
var phase: float = 0.0
## Target facing in rad.
var yaw_target: float = 0.0
## Last hand position of the person, for [method leash_length].
var last_hand: Vector3 = Vector3.ZERO
## Whether the position comes from the crowd sim (Rust) instead of [DogMotion].
var from_sim: bool = false
## Current action from the sim, the dog's position there and the bark time left.
var action: int = Act.WALK
var spot: Vector2 = Vector2.ZERO
var bark_left: float = 0.0
## Blend of the current pose (0 none, 1 full) and the pose clock.
var pose: float = 0.0
var clock: float = 0.0
## Bark sound, created on the first bark.
var barker: AudioStreamPlayer3D = null
## Set while its owner is in the water ([CitizenSwim]), and the way it swims along.
var owner_wet := false
var swim := DogSwim.new()


## Builds body, leg joints and leash and puts the dog behind the person.
func setup(p_profile: CitizenProfile, start: Vector2, owner_heading: Vector2) -> void:
	top_level = true
	profile = p_profile
	pos = DogMotion.goal(start, owner_heading)
	position = Vector3(pos.x, 0.0, pos.y)
	body = MeshInstance3D.new()
	body.mesh = CharacterMesh.build(DogParts.body(profile))
	body.position.y = DogParts.LEG_LENGTH
	VisibilityFade.apply(body, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	add_child(body)
	front_legs = _add_leg_pair(DogParts.LEG_JOINT_Z)
	back_legs = _add_leg_pair(-DogParts.LEG_JOINT_Z)
	scale = Vector3.ONE * profile.dog_size
	_add_leash()


## Leg joint at z with a hanging leg pair; the mesh pivot is at the bottom.
func _add_leg_pair(z: float) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = Vector3(0.0, DogParts.LEG_LENGTH, z)
	add_child(joint)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = CharacterMesh.build(DogParts.legs(profile))
	mesh.position = Vector3(0.0, -DogParts.LEG_LENGTH, 0.0)
	VisibilityFade.apply(mesh, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	joint.add_child(mesh)
	return joint


## The neon leash as a box of length 1; it gets scaled to the length.
func _add_leash() -> void:
	leash = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(LEASH_THICKNESS, LEASH_THICKNESS, 1.0)
	leash.mesh = box
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = NeonPalette.LEASH
	material.emission_enabled = true
	material.emission = NeonPalette.LEASH
	material.emission_energy_multiplier = LEASH_ENERGY
	leash.material_override = material
	leash.top_level = true
	VisibilityFade.apply(leash, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	add_child(leash)


## Dog update: target, leash, turning and leg animation.
## The six parameters are allowed here as an exception.
func advance(
	delta: float,
	owner_pos: Vector2,
	owner_heading: Vector2,
	owner_speed: float,
	ground_y: float,
	hand: Vector3
) -> void:
	var before: Vector2 = pos
	if from_sim:
		pos = spot
	else:
		var goal_pos: Vector2 = DogMotion.goal(owner_pos, owner_heading)
		pos = DogMotion.step(pos, goal_pos, owner_pos, owner_speed, delta)
	var moved: float = before.distance_to(pos)
	var land := ground_y if owner_wet else _feet.height(pos.x, pos.y, ground_y)
	position = Vector3(pos.x, swim.height(self, pos, land, owner_wet, delta), pos.y)
	if moved > MOVING_MIN:
		yaw_target = atan2(pos.x - before.x, pos.y - before.y)
	rotation.y = lerp_angle(rotation.y, yaw_target, minf(1.0, TURN_SPEED * delta))
	if not swim.paddle(self):
		_animate_legs(delta, moved)
	_animate_pose(delta)
	_update_leash(hand)


## Sets action and position from the sim (Rust).
func act(p_action: int, p_spot: Vector2, p_bark: float) -> void:
	action = p_action
	spot = p_spot
	from_sim = true
	set_bark(p_bark)


## Guest: the dog ran off and is at [param at]; [constant Vector2.INF] = on the leash.
func mirror_loose(at: Vector2, delta: float) -> void:
	if at != Vector2.INF:
		act(Act.LOOSE, pos.move_toward(at, LOOSE_SPEED * delta), bark_left)
	elif action == Act.LOOSE:
		action = Act.WALK
		from_sim = false


## Bark time left; a new bark plays the sound once.
func set_bark(p_bark: float) -> void:
	if p_bark > bark_left + ALIGN_MIN:
		_bark()
	bark_left = p_bark


## Plays the bark at the dog.
func _bark() -> void:
	if barker == null:
		barker = AudioStreamPlayer3D.new()
		barker.stream = load(SoundPaths.DOG_BARKS[bark_class(profile.dog_size)]) as AudioStream
		barker.pitch_scale = bark_pitch(profile.dog_size)
		barker.volume_db = BARK_DB
		barker.max_distance = BARK_RANGE
		barker.bus = &"SFX"
		add_child(barker)
	barker.play()


## Sniffing dips the nose and wiggles, marking rolls the body and lifts
## the back legs, barking bobs the head.
func _animate_pose(delta: float) -> void:
	clock += delta
	var want: float = 1.0 if action in [Act.SNIFF, Act.MARK] else 0.0
	pose = move_toward(pose, want, POSE_SPEED * delta)
	var sniff: float = pose if action == Act.SNIFF else 0.0
	var mark: float = pose if action == Act.MARK else 0.0
	var bob: float = sin(clock * BARK_SPEED) * BARK_BOB if bark_left > 0.0 else 0.0
	body.rotation.x = sniff * SNIFF_DIP - absf(bob)
	body.rotation.y = sniff * sin(clock * WAG_SPEED) * SNIFF_WAG
	body.rotation.z = mark * MARK_ROLL
	if mark > 0.0:
		back_legs.rotation.z = mark * MARK_LEG
	else:
		back_legs.rotation.z = 0.0


## Walking: advance the phase; standing: legs back to the rest pose.
func _animate_legs(delta: float, moved: float) -> void:
	if moved > MOVING_MIN:
		phase += moved * DogMotion.STRIDE_PER_METER
		front_legs.rotation.x = DogMotion.leg_angle(phase, true)
		back_legs.rotation.x = DogMotion.leg_angle(phase, false)
	else:
		front_legs.rotation.x = move_toward(front_legs.rotation.x, 0.0, REST_SPEED * delta)
		back_legs.rotation.x = move_toward(back_legs.rotation.x, 0.0, REST_SPEED * delta)


## Leash attachment in world coordinates; the scale is in its own transform.
func collar_world() -> Vector3:
	return transform * (DogParts.COLLAR_POINT + Vector3(0.0, HEAD_OFFSET, 0.0))


## Leash: centered between hand and collar, aligned toward the collar side.
func _update_leash(hand: Vector3) -> void:
	last_hand = hand
	leash.visible = action != Act.LOOSE
	var to: Vector3 = collar_world()
	var from: Vector3 = hand
	var length: float = from.distance_to(to)
	var mid: Vector3 = (from + to) * 0.5
	var direction: Vector3 = to - from
	var basis := Basis.IDENTITY
	if length > ALIGN_MIN and absf(direction.normalized().dot(Vector3.UP)) < 1.0 - ALIGN_MIN:
		basis = Basis.looking_at(direction.normalized(), Vector3.UP)
	leash.transform = Transform3D(basis.scaled_local(Vector3(1.0, 1.0, length)), mid)


## Current leash length: distance from the last known hand to the collar.
func leash_length() -> float:
	return last_hand.distance_to(collar_world())


## Size class of the bark: 0 small, 1 medium, 2 large.
static func bark_class(size: float) -> int:
	if size < BARK_SIZE_LIMITS.x:
		return 0
	return 1 if size < BARK_SIZE_LIMITS.y else 2


## Bark pitch: smaller dogs bark higher.
static func bark_pitch(size: float) -> float:
	var t: float = inverse_lerp(0.6, 1.1, size)
	return lerpf(BARK_PITCH.x, BARK_PITCH.y, clampf(t, 0.0, 1.0))
