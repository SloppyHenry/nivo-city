class_name Avatar
extends Node3D
## Player avatar: NivopixelV2 rig (smooth 3D body, monitor head, hair/hat, accessories)
## plus face, motion, phone and job gear on top.

signal rebuilt

var config: AvatarConfig
var skeleton: Skeleton3D
var player: AnimationPlayer
var face: MonitorFace
var motion: AvatarMotion
var phone: AvatarPhone
var gear: JobGear
var dive: DiveGear
var headphones: AvatarHeadphones
var footsteps: Footsteps
var _v2_rig: V2Rig
## Headphones on the head instead of the own headwear ([AvatarHeadphones]).
var _headphones_on: bool = false


func _init() -> void:
	_v2_rig = V2Rig.new()
	_v2_rig.name = "V2Rig"
	add_child(_v2_rig)
	face = MonitorFace.new()
	face.name = "Face"
	add_child(face)
	motion = AvatarMotion.new()
	motion.name = "Motion"
	add_child(motion)
	phone = AvatarPhone.new()
	phone.name = "Phone"
	add_child(phone)
	phone.setup(self, null)
	gear = JobGear.new()
	gear.name = "JobGear"
	add_child(gear)
	gear.setup(self, null)
	dive = DiveGear.new()
	dive.name = "DiveGear"
	add_child(dive)
	headphones = AvatarHeadphones.new()
	headphones.name = "Headphones"
	add_child(headphones)
	headphones.setup(self)
	footsteps = Footsteps.new()
	footsteps.name = "Footsteps"
	add_child(footsteps)
	footsteps.setup(self)


## Builds (or rebuilds) the avatar from [param cfg].
func apply(cfg: AvatarConfig) -> void:
	config = cfg
	var body_rebuilt := _v2_rig.apply(cfg)
	skeleton = _v2_rig.skeleton
	player = _v2_rig.player
	if body_rebuilt:
		phone.rebind(skeleton)
		headphones.rebind(skeleton)
		motion.setup(player, _v2_rig.look, face)
	dive.mount(skeleton, motion, cfg)
	_bind_face()
	face.set_expression(cfg.expression)
	rebuilt.emit()


## The rig rebuilds the head on every change, so the face needs the new mesh.
func _bind_face() -> void:
	if _v2_rig.head_mesh != null:
		face.attach(_v2_rig.head_mesh)
	else:
		face.detach()


## Shows headphones on the head, besides the own headwear; the head itself stays.
func set_headphones(on: bool) -> void:
	if on == _headphones_on:
		return
	_headphones_on = on
	if config != null:
		_v2_rig.set_headphones(on, config)


## Plays the matching reaction to a change in [param slot].
func react(slot: String) -> void:
	motion.react(slot)


## Height of a bone in world coordinates (for camera and reactions).
func bone_position(bone: String) -> Vector3:
	return _v2_rig.bone_position(bone)


## Feet leave prints in the snow ([SnowTrails]); figures stay out of the water's mirror
## pictures ([method CityMirror.leave_out]).
func _enter_tree() -> void:
	add_to_group(SnowTrails.FEET)
	CityMirror.leave_out(self)
