class_name SitFit
extends RefCounted
## Where the hips of a figure end up in the seated end pose of its sit clip, relative to the
## figure's feet origin (figure-local, metres, with its scale). Furniture uses it to put the
## hips onto the seat instead of the origin, so a figure sits on a chair instead of hanging in
## it. Measured once per body model and size by posing the clip's last frame.

## Fallback when the clip or skeleton is missing: hips of a person sitting on a 0.45 m seat,
## and how far the knees reach in front of the hips.
const FALLBACK := Vector3(0.0, 0.5, -0.2)
const FALLBACK_KNEES := 0.45
## The hips bone sits this far (m) above the seat the body rests on.
const HIP_LIFT := 0.07

static var _cache: Dictionary = {}


## Body offset (figure-local) that puts the seated hips at height [param seat_y] above the
## figure's feet origin and [param ahead] metres in front of it (negative: behind).
static func offset(avatar: Avatar, seat_y: float, ahead := 0.0) -> Vector3:
	return offset_for(avatar, AvatarMotion.SIT, seat_y, ahead)


## Like [method offset], measured from a specific clip (e.g. barstool or pub chair clip).
static func offset_for(avatar: Avatar, clip: StringName, seat_y: float, ahead := 0.0) -> Vector3:
	var hips: Vector3 = _pose(avatar, clip).get("hips", end_hips(avatar))
	return Vector3(-hips.x, seat_y + HIP_LIFT - hips.y, ahead - hips.z)


## Hips of [param avatar] at the end of its sit clip (figure-local).
static func end_hips(avatar: Avatar) -> Vector3:
	return _pose(avatar).get("hips", FALLBACK)


## How far (m) the knees of the seated end pose reach in front of the hips.
static func knee_reach(avatar: Avatar) -> float:
	return float(_pose(avatar).get("knie", FALLBACK_KNEES))


## What to move the body by (figure-local) so that its hips are in [param clip] where they are
## in the sit clip: other clips made for a seat start from another height.
static func shift(avatar: Avatar, clip: StringName) -> Vector3:
	var there: Vector3 = _pose(avatar, clip).get("hips", Vector3.INF)
	return Vector3.ZERO if there == Vector3.INF else end_hips(avatar) - there


static func _pose(avatar: Avatar, clip := AvatarMotion.SIT) -> Dictionary:
	if avatar == null or avatar.player == null or avatar.skeleton == null:
		return {}
	if not avatar.player.has_animation(clip):
		return {}
	var cfg := avatar.config
	var body := "%s|%s" % [V2Mapping.body_glb(cfg), V2Rig.scale_for(cfg)] if cfg != null else ""
	var key := "%s|%s" % [body, clip]
	if not _cache.has(key):
		_cache[key] = _measure(avatar, clip)
	return _cache[key]


static func _measure(avatar: Avatar, clip: String) -> Dictionary:
	var p := avatar.player
	var was := p.current_animation
	var at := p.current_animation_position if not was.is_empty() else 0.0
	p.play(clip)
	p.seek(p.get_animation(clip).length, true)
	avatar.skeleton.force_update_all_bone_transforms()
	var hips := _local(avatar, avatar.bone_position("Hips"))
	var knee := _local(avatar, avatar.bone_position("LowerLeg.L"))
	if not was.is_empty():
		p.play(was)
		p.seek(at, true)
	if hips == Vector3.ZERO:
		return {}
	return {"hips": hips, "knie": maxf(0.2, knee.z - hips.z)}


static func _local(avatar: Avatar, point: Vector3) -> Vector3:
	return avatar.to_local(point) if avatar.is_inside_tree() else point
