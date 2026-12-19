class_name PetBody
extends Node3D
## Body of a player's pet: voxel body with leg pairs ([PetParts]), walk and pose animation,
## the glowing leash like the citizens' dogs ([Dog]) and its sound. Where it stands comes from
## the walk in Rust ([PetWalkNative]) or, at home, from [PetHomeView]; this only shows it.

## Acts of `pet_walk.rs`.
enum Act { WALK, STAND, SNIFF, SIT, BALK, SHOULDER }

const TURN_SPEED: float = 8.0
const MOVING_MIN: float = 0.0001
const REST_SPEED: float = 6.0
const POSE_SPEED: float = 4.0
## Sitting tilts the body back and folds the rear legs (rad); sniffing dips the nose.
const SIT_TILT: float = -0.35
const SIT_LEGS: float = 1.2
const SNIFF_DIP: float = 0.3
const WAG_SPEED: float = 12.0
const WAG: float = 0.1
## Balking leans back against the leash.
const BALK_LEAN: float = -0.18
const LEASH_THICKNESS: float = 0.03
const LEASH_ENERGY: float = 2.0
const ALIGN_MIN: float = 0.001
## A petted pet wiggles for this long (s).
const HAPPY_TIME: float = 1.6

var kind: String = ""
var body: MeshInstance3D
var front_legs: Node3D
var back_legs: Node3D
## Glowing leash; null for pets that are not leashed.
var leash: MeshInstance3D = null
var pos := Vector2.ZERO
var action: int = Act.WALK
var _phase: float = 0.0
var _yaw_target: float = 0.0
var _pose: float = 0.0
var _clock: float = 0.0
var _happy: float = 0.0
var _voice: AudioStreamPlayer3D = null
var _purr: AudioStreamPlayer3D = null


## Builds the body of [param p_kind] in fur [param fur_name]; with a leash if [param leashed].
func setup(p_kind: String, fur_name: String, leashed: bool, voice: String) -> void:
	top_level = true
	kind = p_kind
	var color := PetParts.fur(fur_name)
	var profile := PetParts.dog_profile(color, 1.0)
	body = MeshInstance3D.new()
	body.name = "Body"
	if PetParts.SHAPES.has(kind):
		body.mesh = CharacterMesh.build(PetParts.body(kind, color))
	else:
		body.mesh = CharacterMesh.build(DogParts.body(profile))
	body.position.y = PetParts.leg_length(kind)
	add_child(body)
	var legs: VoxelModel = (
		PetParts.legs(kind, color) if PetParts.SHAPES.has(kind) else DogParts.legs(profile)
	)
	front_legs = _leg_pair(legs, PetParts.joint_z(kind))
	back_legs = _leg_pair(legs, -PetParts.joint_z(kind))
	if leashed:
		_add_leash()
	_voice = PetSounds.player(voice)
	if _voice != null:
		add_child(_voice)


func _leg_pair(model: VoxelModel, z: float) -> Node3D:
	var joint := Node3D.new()
	joint.position = Vector3(0.0, PetParts.leg_length(kind), z)
	add_child(joint)
	var mesh := MeshInstance3D.new()
	mesh.mesh = CharacterMesh.build(model)
	mesh.position = Vector3(0.0, -PetParts.leg_length(kind), 0.0)
	joint.add_child(mesh)
	return joint


func _add_leash() -> void:
	leash = MeshInstance3D.new()
	leash.name = "Leine"
	var box := BoxMesh.new()
	box.size = Vector3(LEASH_THICKNESS, LEASH_THICKNESS, 1.0)
	leash.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = NeonPalette.LEASH
	material.emission_enabled = true
	material.emission = NeonPalette.LEASH
	material.emission_energy_multiplier = LEASH_ENERGY
	leash.material_override = material
	leash.top_level = true
	add_child(leash)


## Puts the pet at [param p] on height [param ground_y] doing [param p_action]; animates.
func show_at(p: Vector2, ground_y: float, p_action: int, delta: float) -> void:
	var before := pos
	pos = p
	action = p_action
	var moved := before.distance_to(pos)
	position = Vector3(pos.x, ground_y, pos.y)
	if moved > MOVING_MIN and moved < 5.0:
		_yaw_target = atan2(pos.x - before.x, pos.y - before.y)
	rotation.y = lerp_angle(rotation.y, _yaw_target, minf(1.0, TURN_SPEED * delta))
	_animate(delta, moved if moved < 5.0 else 0.0)


## Turns the pet to [param yaw] at once (on the shoulder, at home).
func face(yaw: float) -> void:
	_yaw_target = yaw
	rotation.y = yaw


## Leash from [param hand] to the collar; hidden without a hand.
func update_leash(hand: Vector3, shown: bool = true) -> void:
	if leash == null:
		return
	leash.visible = shown and visible
	if not leash.visible:
		return
	var to := transform * (PetParts.collar(kind) + Vector3(0.0, PetParts.leg_length(kind), 0.0))
	var length := hand.distance_to(to)
	var direction := to - hand
	var basis := Basis.IDENTITY
	if length > ALIGN_MIN and absf(direction.normalized().dot(Vector3.UP)) < 1.0 - ALIGN_MIN:
		basis = Basis.looking_at(direction.normalized(), Vector3.UP)
	leash.transform = Transform3D(basis.scaled_local(Vector3(1.0, 1.0, length)), (hand + to) * 0.5)


## Plays the kind's sound.
func speak() -> void:
	if _voice != null and is_inside_tree():
		_voice.play()


## Shows joy after petting; the cat purrs.
func cheer() -> void:
	_happy = HAPPY_TIME
	if kind == "katze" and _purr == null:
		_purr = PetSounds.player_for(PetSounds.PURR)
		if _purr != null:
			add_child(_purr)
	if _purr != null:
		_purr.play()
	else:
		speak()


func _animate(delta: float, moved: float) -> void:
	_clock += delta
	_happy = maxf(_happy - delta, 0.0)
	if moved > MOVING_MIN:
		_phase += moved * DogMotion.STRIDE_PER_METER / maxf(PetParts.leg_length(kind), 0.05) * 0.3
		front_legs.rotation.x = DogMotion.leg_angle(_phase, true)
		back_legs.rotation.x = DogMotion.leg_angle(_phase, false)
	else:
		front_legs.rotation.x = move_toward(front_legs.rotation.x, 0.0, REST_SPEED * delta)
		back_legs.rotation.x = move_toward(back_legs.rotation.x, 0.0, REST_SPEED * delta)
	var posed := action in [Act.SIT, Act.SNIFF, Act.BALK]
	_pose = move_toward(_pose, 1.0 if posed else 0.0, POSE_SPEED * delta)
	var tilt := 0.0
	match action:
		Act.SIT:
			tilt = SIT_TILT
		Act.SNIFF:
			tilt = SNIFF_DIP
		Act.BALK:
			tilt = BALK_LEAN
	body.rotation.x = tilt * _pose
	var wiggle := (_pose if action == Act.SNIFF else 0.0) + (1.0 if _happy > 0.0 else 0.0)
	body.rotation.y = sin(_clock * WAG_SPEED) * WAG * minf(wiggle, 1.0)
	if action == Act.SIT:
		back_legs.rotation.x = -SIT_LEGS * _pose
