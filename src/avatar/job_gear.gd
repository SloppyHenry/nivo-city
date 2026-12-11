class_name JobGear
extends Node3D
## Swaps an [Avatar] into its job outfit ([JobOutfit]) inside a [JobPuff] smoke-and-glitter cloud
## and plays the broom-sweeping clip when triggered.

var job := ""
var _avatar: Node3D
var _base_config: AvatarConfig


func setup(avatar: Node3D, _skeleton: Skeleton3D) -> void:
	_avatar = avatar


## Switches the figure into [param new_job] ("strasse_kehren", "pommesbude", or "").
func set_job(new_job: String, base_config: AvatarConfig, with_puff: bool = true) -> void:
	_base_config = base_config
	if new_job == job:
		return
	var apply_now := func() -> void:
		job = new_job
		if _avatar != null and _avatar.has_method("apply") and _base_config != null:
			_avatar.apply(JobOutfit.for_job(_base_config, job))
	if with_puff and _avatar != null and _avatar.is_inside_tree():
		JobPuff.spawn(_avatar.get_parent(), _avatar.global_position, apply_now)
	else:
		apply_now.call()


## Triggers the sweeping clip on the avatar's AnimationPlayer if available.
func swing_broom() -> void:
	if job != JobOutfit.SWEEP_JOB or _avatar == null:
		return
	var ap: AnimationPlayer = _avatar.get("player") as AnimationPlayer
	if ap == null:
		return
	for clip: String in ["kehren", "arbeiten", "winken"]:
		if ap.has_animation(clip):
			ap.play(clip)
			return
