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
	var body_rebuilt := _v2_rig.apply(_shown(cfg))
	skeleton = _v2_rig.skeleton
	player = _v2_rig.player
	if body_rebuilt:
		phone.rebind(skeleton)
		headphones.rebind(skeleton)
		motion.setup(player, _v2_rig.look, face)
	# V2 heads get a face quad over their baked pixel face ([V2Face]).
	if _v2_rig.face_mesh != null:
		face.attach(
			_v2_rig.face_mesh, AvatarColors.color_of("gesicht", int(cfg.colors.get("gesicht", 0)))
		)
	else:
		face.detach()
	face.set_expression(cfg.expression)
	rebuilt.emit()


## Shows headphones on the head instead of the own headwear, or the own headwear again.
func set_headphones(on: bool) -> void:
	if on == _headphones_on:
		return
	_headphones_on = on
	if config != null:
		_v2_rig.apply(_shown(config))


## [param cfg] with headphones as headwear while they are on.
func _shown(cfg: AvatarConfig) -> AvatarConfig:
	if not _headphones_on:
		return cfg
	var out := AvatarConfig.from_dict(cfg.to_dict())
	out.parts["kopfbedeckung"] = "kopfhoerer"
	return out


## Plays the matching reaction to a change in [param slot].
func react(slot: String) -> void:
	motion.react(slot)


## Height of a bone in world coordinates (for camera and reactions).
func bone_position(bone: String) -> Vector3:
	return _v2_rig.bone_position(bone)


## Feet leave prints in the snow ([SnowTrails]).
func _enter_tree() -> void:
	add_to_group(SnowTrails.FEET)
