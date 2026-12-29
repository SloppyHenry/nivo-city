extends "res://tests/test_case.gd"
## The head of a figure is there in every clip, also with a drink on a bar stool: shown, at its
## size and above the shoulders.

const SIZE := 0.02
## Distance (m) of the head from the neck.
const NEAR := 0.03
const FAR := 0.4

var _figure: Avatar


func before_each() -> void:
	_figure = Avatar.new()
	var cfg := AvatarConfig.new()
	cfg.parts["kopfbedeckung"] = "krone"
	_figure.apply(cfg)


func after_each() -> void:
	_figure.free()


## Every part of the head and what it hangs on is switched on.
func _is_shown() -> bool:
	var holder := _figure.skeleton.find_child("HeadHolder", true, false) as Node3D
	if holder == null or holder.get_child_count() < 2:
		return false
	var parts := holder.find_children("*", "Node3D", true, false)
	parts.append(holder)
	var above := holder.get_parent()
	while above != null and above != _figure:
		parts.append(above)
		above = above.get_parent()
	return parts.all(func(n: Node) -> bool: return not n is Node3D or (n as Node3D).visible)


func _bone(bone: String) -> Transform3D:
	var skeleton := _figure.skeleton
	return skeleton.get_bone_global_pose(skeleton.find_bone(bone))


func _clips() -> Array[StringName]:
	var out: Array[StringName] = []
	for clip: StringName in _figure.player.get_animation_list():
		out.append(clip)
	for clip: StringName in NightClips.library().get_animation_list():
		var as_name := NightClips.ensure(_figure.player, clip)
		if not as_name in out:
			out.append(as_name)
	return out


func test_the_head_is_there_in_every_clip() -> void:
	assert_true(_is_shown(), "standing")
	var size := _bone("Head").basis.get_scale()
	var meter := _figure._v2_rig._arm_scale
	var clips := _clips()
	assert_true(NightClips.library_name(NightPose.STOOL_DRINK) in clips, "drinking on a stool")
	assert_true(clips.size() > 40, "clips: %d" % clips.size())
	for clip: StringName in clips:
		_figure.player.play(clip)
		var length := _figure.player.get_animation(clip).length
		for share: float in [0.0, 0.35, 0.7, 1.0]:
			_figure.player.seek(length * share, true)
			var head := _bone("Head")
			var off := (head.basis.get_scale() - size).length()
			assert_true(off < SIZE, "%s: size off by %.3f" % [clip, off])
			var far := head.origin.distance_to(_bone("Neck").origin) * meter
			assert_true(far > NEAR and far < FAR, "%s: %.2f m from the neck" % [clip, far])
		assert_true(_is_shown(), clip)
